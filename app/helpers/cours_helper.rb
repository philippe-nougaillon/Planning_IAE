module CoursHelper
  def disabled_paginate?(params)
    [params[:formation], params[:intervenant]].flatten.compact_blank.empty?
  end

  # Choix de catégories proposés dans le select, filtrés selon le rôle :
  # "Suivi des copies" n'est proposé qu'à l'Accueil, aux Gestionnaires et aux Administrateurs.
  def option_category_choices(user)
    categories = Option.catégories.keys
    categories -= ["suivi_copies"] unless user.peut_gerer_suivi_copies?
    categories.map { |category| [category == "event" ? "évènement" : category, category] }
  end

  # Demandeurs proposés pour une commande ou un évènement : les comptes actifs hors étudiants,
  # plus celui de l'option, pour qu'un réenregistrement ne le remplace jamais par un autre.
  def option_user_choices(user_id)
    options_from_collection_for_select(User.kept.where.not(nom: nil).where.not(role: "étudiant").or(User.where(id: user_id)), :id, :nom_prénom_role, user_id)
  end

  # Options affichables dans le formulaire d'un cours selon le rôle :
  # les options "Suivi des copies" sont masquées aux rôles non autorisés.
  def options_visibles(cour, user)
    return cour.options.to_a if user.peut_gerer_suivi_copies?
    cour.options.reject(&:suivi_copies?)
  end
end
