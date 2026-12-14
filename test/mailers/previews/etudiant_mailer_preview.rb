class EtudiantMailerPreview < ActionMailer::Preview
  include Roadie::Rails::Automatic

  def notifier_modification_cours
    EtudiantMailer.with(to: "test@gmail.com").notifier_modification_cours(Etudiant.first, Cour.find(23173), "[PLANNING IAE Paris] Votre cours du #{I18n.l(Cour.find(23173).debut.to_date, format: :long)} a changé !")
  end

  def welcome_student
    EtudiantMailer.welcome_student(User.first, "[PLANNING IAE Paris] Bienvenue !")
  end

  def convocation
    pdf = ExportPdf.new
    # un cours qui a au moins un étudiant, sinon ça crash
    cour = Cour.where(intervenant_id: Intervenant.examens_ids).joins(:etudiants).last
    etudiant = cour.etudiants.first
    pdf.convocation(cour, etudiant, true, false, false, true, false, "mon super commentaire")
    EtudiantMailer.convocation(etudiant, pdf, cour, "Convocation #{cour.type_examen} - #{cour.nom_ou_ue}")
  end

  def convocation_soutenance
    pdf = ExportPdf.new(page_size: 'A4')
    cour = Cour.where.not(intervenant_id: Intervenant.examens_ids).joins(:etudiants).last
    student = cour.etudiants.first
    pdf.thesis_defense_notice(cour, student)
    EtudiantMailer.convocation_soutenance(student, pdf, cour, "Convocation - #{cour.nom_ou_ue}")
  end

end