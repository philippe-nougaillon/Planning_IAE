namespace :examen do
  task rappel_examen_intervenant: :environment do
    # Envoyer ou relancer le lien du sujet aux intervenants
    ExamPaperRequest.call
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