class FillRemiseDossierSrhFromDossiers < ActiveRecord::Migration[7.2]
  def up
    Intervenant.includes(dossiers: :audits).each do |intervenant|
      last_validation = intervenant.dossiers.flat_map(&:audits)
                                   .select { |audit| Array(audit.audited_changes['workflow_state']).last == Dossier::VALIDE }
                                   .map(&:created_at).max
      next unless last_validation

      intervenant.remise_dossier_srh = last_validation.to_date
      # touch: false, sinon chaque intervenant renseigné repart vers Edusign à la synchronisation suivante
      intervenant.save(validate: false, touch: false)
    end
  end
end
