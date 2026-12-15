class ToolsMailerPreview < ActionMailer::Preview
  def nouvelle_commande
    ToolsMailer.with(option_params(commande, "Nouvelle commande")).nouvelle_commande
  end
  def commande_modifiée
    ToolsMailer.with(option_params(commande, "Commande modifiée")).commande_modifiée
  end
  def commande_supprimée
    ToolsMailer.with(option_params(commande, "Commande supprimée")).commande_supprimée
  end
  def new_event
    ToolsMailer.with(option_params(event, "Nouvel évènement")).nouvelle_commande
  end
  def updated_event
    ToolsMailer.with(option_params(event, "Évènement modifié")).commande_modifiée
  end
  def deleted_event
    ToolsMailer.with(option_params(event, "Évènement supprimé")).commande_supprimée
  end
  def rappel_commandes
    ToolsMailer.with(cours: Cour.joins(:options).where(options: {catégorie: :commande}).last(5)).rappel_commandes
  end
  def room_too_small
    ToolsMailer.with(cours: Cour.joins(:salle).last(200).select(&:manque_de_places?).group_by { |cour| cour.debut.to_date }.values.last, title: "[PLANNING] Logistique à prévoir").room_too_small
  end
  def extra_security_agent
    cour = Cour.joins(:salle).where.not(salles: {bloc: "Z"}).last
    cour.options.build(catégorie: :event, description: "Remise des diplômes", students_count: cour.salle.places + 20)
    ToolsMailer.with(cours: [cour], title: "[PLANNING] Prévoir un ADS supplémentaire").extra_security_agent
  end

  private

  def commande
    Option.commande.last
  end

  def event
    Option.event.last || Option.new(catégorie: :event, cour: Cour.last, user: User.first, description: "Remise des diplômes", students_count: 120)
  end

  def option_params(option, label)
    { cour: option.cour, option: option, old_commentaires: "thé * 2, café * 3", old_user: User.first, title: "[PLANNING] #{label} pour le #{I18n.l option.cour.debut, format: :long}" }
  end
end
