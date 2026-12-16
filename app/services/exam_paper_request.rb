class ExamPaperRequest < ApplicationService

  def initialize(cour = nil)
    @cour = cour
  end

  def call
    # Envoyer ou relancer le lien du sujet aux intervenants
    jours_rappel = [60, 30, 20, 10, 7, 5, 3]

    # Sans intervenant en binôme, un examen est laissé de côté : ni sujet, ni liaison, ni demande
    examens = Cour
                .joins(:intervenant_binome)
                .where("cours.debut >= ?", Date.today)
                .where(intervenant_id: Intervenant.examens_ids)
                .order(:debut)

    examens_groupe = examens.group_by do |cour|
      # Un tiers-temps peut commencer à une autre heure : il est relié à l'examen d'un autre type de la même formation, du même binôme, du même jour et de la même UE (du même nom si l'une des deux UE n'est pas remplie)
      examen = if cour.type_examen == "Examen Tiers-Temps"
        examens.find { |other| other.formation_id == cour.formation_id && other.intervenant_binome_id == cour.intervenant_binome_id && other.debut.to_date == cour.debut.to_date && other.type_examen != cour.type_examen && same_unit_or_name?(other, cour) }
      else
        cour
      end

      examen ? [examen.debut, examen.intervenant_binome_id, normalized_name(examen)] : cour
    end

    # Demande faite depuis un cours : uniquement cet examen et ceux qui lui sont reliés
    examens_groupe = examens_groupe.select { |data_examen, cours_examen| cours_examen.include?(@cour) } if @cour

    examens_groupe.each do |data_examen, cours_examen|
      # Représente le premier cours associé à l'examen, en tant que model, comme les cours ont tous les caractéristiques d'un même examen
      model_examen = cours_examen.first

      # Demande faite depuis un cours : le mail de demande de sujet (celui des 60 jours) part quel que soit le jour
      nombre_jours = @cour ? 60 : model_examen.days_between_today_and_debut

      # Si le nombre de jours restant avant la date d'examen atteint le seuil de relance, envoyer le mail de rappel correspondant
      if jours_rappel.include?(nombre_jours)

        # Sujet commun aux cours concernés : le plus avancé dans le workflow, créé si pas existant
        sujet = cours_examen.filter_map(&:sujet).min_by { |sujet| [Sujet::STATES_MOST_ADVANCED_FIRST.index(sujet.workflow_state), sujet.id] } || Sujet.create
        cours_examen.reject { |examen| examen.sujet_id == sujet.id }.each do |examen|
          examen.sujet_id = sujet.id
          examen.save(validate: false)
        end

        # Le sujet doit avoir un workflow correspondant à une relance ou à envoyer ou non comforme
        if sujet.can_relancer? && sujet.cour.intervenant_binome
          SujetExamenJob.perform_later(sujet.cour, sujet, nombre_jours)
        end
      end
    end
  end

  private

    def same_unit_or_name?(other, cour)
      if other.code_ue && cour.code_ue
        other.code_ue == cour.code_ue
      else
        normalized_name(other) == normalized_name(cour)
      end
    end

    # Le nom sans accents, ni majuscules, ni espaces au début et à la fin
    def normalized_name(cour)
      ActiveSupport::Inflector.transliterate(cour.nom.to_s).strip.downcase
    end
end
