namespace :examen do
  task rappel_examen_intervenant: :environment do
    # Envoyer ou relancer le lien du sujet aux intervenants
    jours_rappel = [60, 30, 20, 10, 7, 5, 3]

    examens_groupe = Cour
                .where("cours.debut >= ?", Date.today)
                .where(intervenant_id: Intervenant.examens_ids)
                .order(:debut)
                .group_by { |cour| [cour.debut, cour.intervenant_binome_id, cour.nom] }

    examens_groupe.each do |data_examen, cours_examen|
      # Représente le premier cours associé à l'examen, en tant que model, comme les cours ont tous les caractéristiques d'un même examen 
      model_examen = cours_examen.first

      nombre_jours = model_examen.days_between_today_and_debut

      # Si le nombre de jours restant avant la date d'examen atteint le seuil de relance, envoyer le mail de rappel correspondant
      if jours_rappel.include?(nombre_jours)

        # Sujet commun aux cours concernés : le plus avancé dans le workflow, créé si pas existant
        sujet = cours_examen.filter_map(&:sujet).min_by { |sujet| [Sujet::STATES_MOST_ADVANCED_FIRST.index(sujet.workflow_state), sujet.id] } || Sujet.create
        cours_examen.reject { |examen| examen.sujet_id == sujet.id }.each do |examen|
          examen.sujet_id = sujet.id
          examen.save(validate: false)
        end

        # Le sujet doit avoir un workflow correspondant à une relance ou à envoyer ou non comforme
        if sujet.can_relancer?
          SujetExamenJob.perform_later(sujet.cour, sujet, nombre_jours)
        end
      end
    end
  end

  task archiver_sujet_passe: :environment do
    examen_yesterday = Cour.where("DATE(cours.fin) < ?", Date.today).where(intervenant_id: Intervenant.examens_ids)
    examen_yesterday.each do |cour|
      if sujet = cour.sujet
        # Archive le sujet des examens passés
        # Si l'archivage est impossible, on ne fait rien
        if sujet.can_archiver?
          sujet.archiver!
          sujet.sujet.purge
        end
      end
    end
  end
end