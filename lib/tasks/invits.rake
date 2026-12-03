namespace :invits do
    
    desc "Relancer par email"
    task :relancer, [:enregistrer] => :environment do |task, args|

        # Ne pas se lancer si week-end (samedi=6, dimanche=0)
        next if [6,0].include?(Date.today.wday)
        
        délai = 4.days

        invitations = Invit
                        .with_envoyé_state
                        .or(Invit.with_relance1_state)
                        .or(Invit.with_relance2_state)
                        .or(Invit.with_relance3_state)
                        .where("DATE(updated_at) <= ?", Date.today - délai)
                        # Les invitations de surveillance d'examen ont leur propre relance datée
                        # (tâche invits:relancer_surveillance_examens : J-15 et J-4 avant l'examen)
                        .where.not(cour_id: Cour.examens.select(:id))

        # Envoyer à nouveau (relancer) toutes les invitations
        invitations.each do | invit |
            #TODO : check à faire : la relance ne se fait probablement pas, et la mettre dans un mail_log (c.f. invits_controller.rb)
            invit.relancer!
        end

        puts "-- Traitement terminé --"
        puts "#{invitations.size} invitations(s) traitée(s)"
    end

    desc "Rappeler les surveillances d'examen (J-15 et J-4 avant la date de l'examen)"
    task :relancer_surveillance_examens, [:enregistrer] => :environment do |task, args|

        examens_ids = Intervenant.examens_ids
        next if examens_ids.blank?

        # Jalons de rappel : nombre de jours avant la date de l'examen (cour.debut)
        jalons = [15, 4]
        # États encore en attente d'une réponse du surveillant
        états_en_attente = [Invit::ENVOYE, Invit::RELANCE1, Invit::RELANCE2, Invit::RELANCE3]

        dates_cibles = jalons.map { |jours| Date.today + jours.days }

        invitations = Invit
                        .where(workflow_state: états_en_attente)
                        .joins(:cour)
                        .where(cours: { intervenant_id: examens_ids })
                        .where("DATE(cours.debut) IN (?)", dates_cibles)
                        .where.not(cours: { etat: Cour.etats.values_at(:annulé, :reporté) })
                        .reorder("cours.debut")

        invitations.group_by { |invit| [invit.intervenant, (invit.cour.debut.to_date - Date.today).to_i] }.each do |(intervenant, jours_restants), invits|
            title = "[IAE-PARIS] RELANCE SURVEILLANCE D'EXAMEN"

            invits.each { |invit| invit.relancer! if invit.can_relancer? }
            mailer_response = InvitMailer.with(intervenant: intervenant, invits: invits, title: title).surveillance_follow_up.deliver_now
            MailLog.create(user_id: 0, message_id: mailer_response.message_id, to: intervenant.email, subject: "Rappel surveillance (J-#{ jours_restants })", title: title)
        end

        puts "-- Traitement terminé --"
        puts "#{invitations.size} invitation(s) de surveillance relancée(s)"
    end

    desc "Rappeler aux surveillants confirmés leurs surveillances d'examen (J-10 et J-5 avant la date de l'examen)"
    task :rappel_surveillants_examens, [:enregistrer] => :environment do |task, args|

        examens_ids = Intervenant.examens_ids
        next if examens_ids.blank?

        jalons = [10, 5]
        nb_rappels = 0

        jalons.each do |jours|
            date_cible = Date.today + jours.days

            options = Option.surveillance_2
                            .where.not(intervenant_id: nil)
                            .joins(:cour)
                            .where(cours: { intervenant_id: examens_ids })
                            .where("DATE(cours.debut) = ?", date_cible)
                            .where.not(cours: { etat: Cour.etats.values_at(:annulé, :reporté) })
                            .includes(:intervenant, cour: [:formation, :salle])

            options.group_by do |option|
                tiers_temps = option.cour.type_examen == "Examen Tiers-Temps"
                same_exam = if option.cour.code_ue.present?
                                { code_ue: option.cour.code_ue }
                            elsif option.cour.nom.present?
                                { nom: option.cour.nom }
                            end
                ordi_tablette = tiers_temps && same_exam.present? &&
                                Cour.where(intervenant_id: examens_ids, formation_id: option.cour.formation_id).where(same_exam)
                                    .where("DATE(cours.debut) = ?", date_cible)
                                    .joins(:sujet).where(sujets: { ordi_tablette: true }).exists?
                [option.intervenant, tiers_temps, ordi_tablette]
            end.each do |(surveillant, tiers_temps, ordi_tablette), options_du_jour|
                if surveillant.email.blank?
                    puts "!KO => Manque l'adresse email de '#{surveillant.nom_prenom}'"
                    next
                end

                cours = options_du_jour.map(&:cour).uniq.sort_by(&:debut)
                title = "[IAE-PARIS] RAPPEL SURVEILLANCE D'EXAMEN du #{ I18n.l cours.first.debut, format: :long }#{ ' (1/3 temps)' if tiers_temps }"
                mailer_response = InvitMailer.with(intervenant: surveillant, cours: cours, tiers_temps: tiers_temps, ordi_tablette: ordi_tablette, title: title).rappel_surveillance.deliver_now
                MailLog.create(user_id: 0, message_id: mailer_response.message_id, to: surveillant.email, subject: "Rappel surveillance (J-#{ jours })", title: title)
                nb_rappels += 1
            end
        end

        puts "-- Traitement terminé --"
        puts "#{nb_rappels} rappel(s) envoyé(s) aux surveillants"
    end

    desc "Informer les intervenants des cours confirmés"
    task :informer_intervenants, [:enregistrer] => :environment do |task, args|
        # s'il y a eu des confirmations ce jour
        if Invit.with_confirmée_state.where("DATE(updated_at) = ?", Date.today).any?
            # envoyer à chaque intervenants la liste des cours confirmés
            Invit.with_confirmée_state.where("DATE(updated_at) = ?", Date.today).pluck(:intervenant_id).uniq.each do | id |
                InvitMailer.with(intervenant_id: id).informer_intervenant.deliver_now
            end
        end    
    end

    desc "Informer les gestionnaires des nouvelles disponibilités"
    task :informer_gestionnaires, [:enregistrer] => :environment do |task, args|
        # s'il y a eu des dispos ce jour
        @invits = Invit.where("DATE(invits.updated_at) = ?", Date.today - 1.day)
        if @invits.with_disponible_state.or(@invits.with_pas_disponible_state).any?
            # Envoyer à chaque gestionnaire
            User.where(id: @invits.with_disponible_state
                                  .or(@invits.with_pas_disponible_state)
                                  .joins(:cour, :formation)
                                  .pluck('formations.user_id', 'invits.user_id')
                                  .flatten)
                .pluck(:id)
                .each do | gestionnaire_id |

                InvitMailer.with(gestionnaire_id: gestionnaire_id).informer_gestionnaire.deliver_now  
                puts "Envoyé à gestionnaire #" + gestionnaire_id.to_s
            end
        end
    end

end