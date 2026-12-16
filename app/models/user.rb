# Encoding: UTF-8

class User < ApplicationRecord
  include Discard::Model

  include PgSearch::Model
	multisearchable against: [:nom, :email]
  
  audited
  
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :rememberable and :omniauthable,
  devise :two_factor_authenticatable,
         :recoverable, :trackable, :validatable, :registerable, :timeoutable, :session_limitable

  belongs_to :formation, optional: true   
  has_many :notes

  validates :nom, :prénom, :role, presence: true    

  enum :role, {étudiant: 0, 
              intervenant: 1, 
              enseignant: 2, 
              accueil: 3, 
              rh: 4, 
              gestionnaire: 5,
              administrateur: 6 }
  
  enum :otp_method, {email: 0, app: 1}

  default_scope { order(:nom) } 

  def admin?
    self.role == 'administrateur'
  end

  # Rôles autorisés à voir et modifier l'option "Suivi des copies" d'un cours
  def peut_gerer_suivi_copies?
    accueil? || gestionnaire? || administrateur?
  end

  def reserver?
    false
  end

  def username 
    "
    #{self.email.split('@').first}
    (#{self.role.humanize})
    "
  end

  def isRHGroupMember?
    self.rh?
  end

  def nom_et_prénom
    "#{self.nom.upcase if self.nom} #{self.prénom.upcase if self.prénom}"
  end 

  def prénom_et_nom
		"#{self.try(:prénom)} #{self.try(:nom)}" 
  end

  def nom_prénom_role
    "#{self&.nom&.upcase} #{self&.prénom&.humanize} (#{self.role.upcase})"
  end

  # wish for discarded users to be unable to login and stop their session
  def active_for_authentication?
    super && !self.discarded?
  end

  def role_number
    User.roles[self.role]
  end

  def self.xls_headers
    [ 'nom','prénom','email', 'mobile', 'rôle' ]
  end

  # Pour donner le role 'gestionnaire' à un partenaire
  # qui pourra modifier que les cours de ses formations
  def partenaire_qse?
    ["d.gbedemah@icp.fr","m.danet@icp.fr","c.bouteloup@icp.fr","c.demazieres@icp.fr"].include?(self.email)
  end

  def unlinked?
    return ( self.étudiant? && Etudiant.find_by("LOWER(etudiants.email) = ?", self.email.downcase).nil? ) || ( (self.intervenant? || self.enseignant?) && Intervenant.find_by("LOWER(intervenants.email) = ?", self.email.downcase).nil? )
  end

  def accueil_vacataire?
    self.email == "vacaccueil@iae.pantheonsorbonne.fr"
  end

  def self.for_edusign_logs_select
    users = User.where(id: EdusignLog.pluck(:user_id)).map { |u| [u.prénom_et_nom, u.id] }
    users << ["Serveur", 0]
    users.sort
  end

  def super_admin?
    ENV['USER_JOBS_AUTHORIZATION_IDS']
      .to_s
      .split(',')
      .map(&:to_i)
      .include?(id)
  end

  def imprimeur_sujets?
    ENV['USER_IMPRESSION_SUJETS_IDS']
      .to_s
      .split(',')
      .map(&:to_i)
      .include?(id)
  end

  def exam_staff?
    ENV['EXAMEN_STAFF_IDS']
      .to_s
      .split(',')
      .map(&:to_i)
      .include?(id)
  end

  def self.exam_staff
    kept.where(id: ENV['EXAMEN_STAFF_IDS'].to_s.split(','))
  end

  def event_staff?
    ENV['USER_EVENT_AUTHORIZATION_IDS']
      .to_s
      .split(',')
      .map(&:to_i)
      .include?(id)
  end

  def self.generate_random_password
    # Définition des bases en retirant les caractères prêtant à confusion
    minuscules = ('a'..'z').to_a - ['l']
    majuscules = ('A'..'Z').to_a - ['O', 'I']
    chiffres = ('1'..'9').to_a
    symboles = "!@#$%&*-+=?".chars

    tous_les_caracteres = minuscules + majuscules + chiffres + symboles

    # Garantie d'avoir au moins un caractère de chaque type
    mot_de_passe = [
      minuscules.sample(random: SecureRandom),
      majuscules.sample(random: SecureRandom),
      chiffres.sample(random: SecureRandom),
      symboles.sample(random: SecureRandom)
    ]

    # Remplissage pour atteindre 12 caractères
    8.times do
      mot_de_passe << tous_les_caracteres.sample(random: SecureRandom)
    end

    # Mélange sécurisé et conversion en chaîne (String)
    mot_de_passe.shuffle(random: SecureRandom).join
  end

  def intervenant_permanent?
    return false unless self.intervenant?
    intervenant = Intervenant.where("LOWER(intervenants.email) = ?", self.email.downcase).first
    return false if intervenant.nil?
    ['Permanent', 'PR', 'MCF', 'MCF_HDR', 'PAST', 'PRAG'].include?(intervenant.status)
  end

  private

    def timeout_in
      self.étudiant? ? 30.days : 24.hours
    end
end
