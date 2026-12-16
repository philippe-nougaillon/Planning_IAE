class Sujet < ApplicationRecord
  include Workflow
  include WorkflowActiverecord

  audited

  extend FriendlyId
  friendly_id :slug_candidates, use: :slugged

  belongs_to :mail_log, optional: true
  belongs_to :user, optional: true
  
  has_many :cours
  has_many :formations, through: :cours

  has_one_attached :sujet

  scope :ordered, -> {order(updated_at: :desc)}

  before_destroy :delete_cours_association

  # WORKFLOW

  ENVOYE  = 'envoyé'
  RELANCE1  = 'relancé 1 fois'
  RELANCE2  = 'relancé 2 fois'
  RELANCE3  = 'relancé 3 fois'
  RELANCE4  = 'relancé 4 fois'
  RELANCE5  = 'relancé 5 fois'
  RELANCE6  = 'relancé 6 fois'
  RELANCE7  = 'relancé 7 fois'
  RELANCE8  = 'relancé 8 fois'
  RELANCE9  = 'relancé 9 fois'
  RELANCE10 = 'relancé 10 fois'
  DEPOSE  = 'déposé'
  VALIDE  = 'validé'
  IMPRIME = 'imprimé'
  REJETE  = 'non_conforme'
  ARCHIVE = 'archivé'

  STATES_MOST_ADVANCED_FIRST = [ARCHIVE, IMPRIME, VALIDE, REJETE, DEPOSE, RELANCE10, RELANCE9, RELANCE8, RELANCE7, RELANCE6, RELANCE5, RELANCE4, RELANCE3, RELANCE2, RELANCE1, ENVOYE]

  workflow do
    state ENVOYE, meta: {style: 'badge-primary'} do
      event :relancer, transitions_to: RELANCE1
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end

    state RELANCE1, meta: {style: 'badge-info'} do
      event :relancer, transitions_to: RELANCE2
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end

    state RELANCE2, meta: {style: 'badge-info'} do
      event :relancer, transitions_to: RELANCE3
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end
    
    state RELANCE3, meta: {style: 'badge-info'} do
      event :relancer, transitions_to: RELANCE4
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end

    state RELANCE4, meta: {style: 'badge-info'} do
      event :relancer, transitions_to: RELANCE5
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end

    state RELANCE5, meta: {style: 'badge-info'} do
      event :relancer, transitions_to: RELANCE6
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end

    state RELANCE6, meta: {style: 'badge-info'} do
      event :relancer, transitions_to: RELANCE7
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end

    state RELANCE7, meta: {style: 'badge-info'} do
      event :relancer, transitions_to: RELANCE8
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end

    state RELANCE8, meta: {style: 'badge-info'} do
      event :relancer, transitions_to: RELANCE9
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end

    state RELANCE9, meta: {style: 'badge-info'} do
      event :relancer, transitions_to: RELANCE10
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end

    state RELANCE10, meta: {style: 'badge-info'} do
      event :relancer, transitions_to: RELANCE1
      event :déposer, transitions_to: DEPOSE
      event :archiver, transitions_to: ARCHIVE
    end
    
    state DEPOSE, meta: {style: 'badge-warning'} do
      event :valider, transitions_to: VALIDE
      event :rejeter, transitions_to: REJETE
      event :archiver, transitions_to: ARCHIVE
    end

    state VALIDE, meta: {style: 'badge-success'} do
      event :imprimer, transitions_to: IMPRIME
      event :archiver, transitions_to: ARCHIVE
    end

    state IMPRIME, meta: {style: 'bg-teal-600 border-teal-600'} do
      event :archiver, transitions_to: ARCHIVE
    end

    state REJETE, meta: {style: 'badge-error'} do
      event :déposer, transitions_to: DEPOSE
      event :relancer, transitions_to: RELANCE1
      event :archiver, transitions_to: ARCHIVE
    end

    state ARCHIVE, meta: {style: 'badge-secondary'}
  end

  def style
    self.current_state.meta[:style]
  end

  # pour que le changement se voit dans l'audit trail
  def persist_workflow_state(new_value)
    self[:workflow_state] = new_value
    save!
  end

  # on liste d'abord un examen / examen_rattrapage avant un tiers-temps, pour ne pas potentiellement citer "Examen tiers-temps" dans une demande de sujet.
  def cour
    self.cours.where.not(intervenant_id: ENV["INTERVENANT_EXAMEN_TIERS_TEMPS_ID"]).first || self.cours.first
  end

  def nbr_etudiants
    self.formations.distinct.sum(&:calc_nbr_etudiants)
  end

  def nbr_copies_avec_ajout
    (nbr_copies * 1.15).ceil if nbr_copies
  end

  def delete_cours_association
    # Pas de update_all pour gérer les cours non valides (c.f bypass)
    self.cours.each do |cour|
      cour.update(sujet_id: nil)
      cour.save(validate: false)
    end
  end

private

  # only one candidate for an nice id; one random UDID
  def slug_candidates
    [SecureRandom.uuid]
  end
end
