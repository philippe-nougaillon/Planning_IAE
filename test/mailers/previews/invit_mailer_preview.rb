# Preview all emails at http://localhost:3000/rails/mailers/invit_mailer
class InvitMailerPreview < ActionMailer::Preview
  def envoyer_invitation
    InvitMailer.with(invit: Invit.first).envoyer_invitation
  end

  # Notification envoyée à EXAMEN_MAIL quand un surveillant répond à une invitation d'examen
  def informer_examens
    invit = invit_examen
    invit.workflow_state = 'disponible'
    invit.reponse = "Je suis disponible pour cette session d’examens." if invit.reponse.blank?
    InvitMailer.with(invit: invit, title: "[PLANNING] Réponse de surveillance").informer_examens
  end

  def proposition_de_surveillance
    invits = Invit.where(categorie: :surveillance).limit(2).to_a
    invits = [invit_examen] if invits.empty?
    InvitMailer.with(intervenant: invits.first.intervenant, invits: invits, title: "[IAE-PARIS] SURVEILLANCES D'EXAMEN du #{ I18n.l DateTime.now.to_date }").proposition_de_surveillance
  end

  def surveillance_follow_up
    invits = Invit.where(categorie: :surveillance).limit(2).to_a
    invits = [invit_examen] if invits.empty?
    InvitMailer.with(intervenant: invits.first.intervenant, invits: invits, title: "[IAE-PARIS] RELANCE SURVEILLANCE D'EXAMEN").surveillance_follow_up
  end

  def confirmation_surveillance
    InvitMailer.with(invit: invit_examen, title: "[IAE-PARIS] SURVEILLANCES D'EXAMEN du #{ I18n.l DateTime.now, format: :long }").confirmation_surveillance
  end

  def rappel_surveillance
    cours = Cour.where(intervenant_id: Intervenant.examens_ids).order(:debut).last(2)
    InvitMailer.with(intervenant: Intervenant.surveillants.first, cours: cours, title: "[IAE-PARIS] RAPPEL SURVEILLANCE D'EXAMEN du #{ I18n.l cours.first.debut, format: :long }").rappel_surveillance
  end

  def rappel_surveillance_tiers_temps
    cours = Cour.where(intervenant_id: ENV["INTERVENANT_EXAMEN_TIERS_TEMPS_ID"]).order(:debut).last(2)
    InvitMailer.with(intervenant: Intervenant.surveillants.first, cours: cours, tiers_temps: true, title: "[IAE-PARIS] RAPPEL SURVEILLANCE D'EXAMEN du #{ I18n.l cours.first.debut, format: :long } (1/3 temps)").rappel_surveillance
  end

  def rappel_surveillance_tiers_temps_ordinateur
    cours = Cour.where(intervenant_id: ENV["INTERVENANT_EXAMEN_TIERS_TEMPS_ID"]).order(:debut).last(2)
    InvitMailer.with(intervenant: Intervenant.surveillants.first, cours: cours, tiers_temps: true, ordi_tablette: true, title: "[IAE-PARIS] RAPPEL SURVEILLANCE D'EXAMEN du #{ I18n.l cours.first.debut, format: :long } (1/3 temps)").rappel_surveillance
  end

  # def validation_invitation
  #   InvitMailer.with(invit: Invit.first).validation_invitation
  # end

  # def rejet_invitation
  #   InvitMailer.with(invit: Invit.first).rejet_invitation
  # end

  # def confirmation_invitation
  #   InvitMailer.with(invit: Invit.first).confirmation_invitation
  # end

  def informer_intervenant
    InvitMailer.with(intervenant_id: Invit.last.intervenant.id).informer_intervenant
  end

  def informer_gestionnaire
    InvitMailer.with(gestionnaire_id: 7).informer_gestionnaire
  end

  private

  # Invitation portant sur un cours-examen, pour un intervenant au statut Surveillant.
  # Utilise une invitation existante si disponible, sinon en construit une en mémoire.
  def invit_examen
    Invit.joins(:cour).where(cours: { intervenant_id: Intervenant.examens_ids }).first ||
      Invit.new(cour: Cour.examens.first,
                intervenant: Intervenant.surveillants.first,
                nom: "Examen final")
  end

end
