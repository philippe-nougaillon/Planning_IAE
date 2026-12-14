class Option < ApplicationRecord
  audited associated_with: :cour

  belongs_to :cour
  belongs_to :user
  belongs_to :intervenant, optional: true

  enum :catégorie, {
    commande: 0,
    surveillance: 1,
    fusion: 2,
    suivi_copies: 3,
    surveillance_2: 4,
    event: 5
  }

  # Une seule option par catégorie et par cours, SAUF pour surveillance_2 :
  # on peut ajouter plusieurs options surveillance_2 (un intervenant chacune).
  validates :catégorie, uniqueness: {scope: [:cour_id]}, unless: :surveillance_2?
  # Pour surveillance_2, on impose un intervenant et on évite les doublons sur le cours.
  validates :intervenant_id, presence: true, uniqueness: {scope: [:cour_id]}, if: :surveillance_2?

  DONE_STAMP = /\r\n\r\nFait le [^\r\n]*/

  before_save     :mark_undone, if: Proc.new { |option| option.fait? && option.description.gsub(DONE_STAMP, '') != option.description_was.gsub(DONE_STAMP, '') }
  around_update   :check_send_commande_email, if: Proc.new { |option| option.logistics? }
  after_create    :check_send_new_commande_email, if: Proc.new { |option| option.logistics? }
  around_destroy  :send_delete_commande_email, if: Proc.new { |option| option.logistics? }

  after_create    :send_fusion_notification, if: Proc.new { |option| option.fusion? }

  def logistics?
    commande? || event?
  end

  def extra_security_agent?
    event? && cour.salle && cour.salle.places_manquantes(students_count.to_i) > 0 && cour.salle.bloc != 'Z'
  end

  def check_send_commande_email
    old_commentaires = description_was
    yield
    commande_status = determine_statut_commande(old_commentaires, description)
    send_email_commande(commande_status, old_commentaires)
  end

  def determine_statut_commande(old_commentaires, new_commentaires)
    if !new_commentaires.blank?
      if !old_commentaires.blank?
      'modifiée'
      else
        'ajoutée'
      end
    else
      ''
    end
  end

  def send_email_commande(commande_status, old_commentaires)
    title = ""
    case commande_status
    when 'modifiée'
      title = "[PLANNING] #{event? ? 'Évènement modifié' : 'Commande modifiée'} pour le #{I18n.l self.cour.debut, format: :long}"
      mailer_response = ToolsMailer.with(cour: self.cour, option: self, old_commentaires: old_commentaires, old_user: User.find(user_id_before_last_save), title: title).commande_modifiée.deliver_now
    when 'supprimée'
      title = "[PLANNING] #{event? ? 'Évènement supprimé' : 'Commande supprimée'} pour le #{I18n.l self.cour.debut, format: :long}"
      mailer_response = ToolsMailer.with(cour: self.cour, option: self, old_commentaires: old_commentaires, title: title).commande_supprimée.deliver_now
    when 'ajoutée'
      title = "[PLANNING] #{event? ? 'Nouvel évènement' : 'Nouvelle commande'} pour le #{I18n.l self.cour.debut, format: :long}"
      mailer_response = ToolsMailer.with(cour: self.cour, option: self, title: title).nouvelle_commande.deliver_now
    end
    MailLog.create(user_id: 0, message_id: mailer_response.message_id, to: "logistique@iae.pantheonsorbonne.fr", subject: event? ? "Évènement #{commande_status.chop}" : "Commande #{commande_status}", title: title)
  end

  def check_send_new_commande_email
    send_email_commande('ajoutée', nil)
  end

  def send_delete_commande_email
    description = self.description
    yield
    send_email_commande('supprimée', description)
  end

  def send_fusion_notification
    title = "[PLANNING] Nouvelle fusion pour le #{I18n.l self.cour.debut, format: :long}"
    to = "logistique@iae.pantheonsorbonne.fr"
    mailer_response = ToolsMailer.with(cour: self.cour, title: title, to: to).nouvelle_fusion.deliver_now
    MailLog.create(user_id: self.audits.first.user_id, message_id: mailer_response.message_id, to: to, subject: "Fusion ajoutée", title: title)
  end

  def mark_undone
    self.fait = false
    self.description = description.gsub(DONE_STAMP, '')
  end
end
