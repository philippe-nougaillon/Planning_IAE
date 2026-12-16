Rails.application.routes.draw do
  mount MissionControl::Jobs::Engine, at: "/jobs"

  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  devise_for :users, controllers: {
    registrations: 'users/registrations'
  }

  resources :invits, only: [:index, :show] do
    member do
      get :envoyer 
      get :relancer 
      get :valider 
      get :rejeter 
      get :confirmer 
      get :archiver
      post :validation
    end
    collection do
      post :action
    end
  end

  resources :formations do
    resources :vacations, only: [:create, :update, :destroy], module: :formations
    collection do
      post :action
      post :action_do
    end
  end

  resources :intervenants do
    member do
      get :invitations
      get :calendrier
      get :sujets
    end
    collection do
      get :is_specific_intervenant
    end
  end

  resources :users do
    member do
      get :reactivate
    end
    collection do
      get :qrcode_otp
      get :mail_otp
      post :enable_otp
      post :disable_otp
      post :send_otp
    end
  end

  resources :fermetures
  resources :etudiants do
    collection do
      post :action
      post :action_do
    end
  end
  resources :documents
  resources :unites

  resources :cours do
    collection do
      get :planning, to: 'cours#index_slide'
      get :pre_action
      post :action
      post :action_do
      get :signature_etudiant
      get :signature_intervenant
      patch :signature_etudiant_do
      patch :signature_intervenant_do
    end
    member do
      delete :delete_attachment
    end
  end

  get :mes_sessions_etudiant, to: 'cours#mes_sessions_etudiant', as: :mes_sessions_etudiant
  get :mes_sessions_intervenant, to: 'cours#mes_sessions_intervenant', as: :mes_sessions_intervenant


    
  resources :salles do
    collection do
      get :occupation
      get :libres
    end
  end

  resources :dossiers do
    member do
      get :deposer_done
      get :envoyer
      get :valider
      get :rejeter
      get :relancer
      get :archiver
      patch :deposer
    end
    collection do
      post :action
      post :action_do
    end
  end

  resources :import_logs do
    member do
      get :download_imported_file
    end
  end

  resources :envoi_logs do
    member do
      get :activer
      get :tester
      get :suspendre
      get :annuler
    end
    collection do
      get :envoyer
    end
  end

  resources :mail_logs, only: %i[ index show ] do
    collection do
      get :refresh
    end
  end

  namespace :tools do
    get :index

    get :import
    get :import_intervenants
    get :import_utilisateurs
    get :import_etudiants
    get :export
    get :export_intervenants
    get :export_utilisateurs
    get :export_etudiants
    get :export_formations
    get :export_vacations
    get :export_etat_liquidatif_collectif
    get :export_codir
    get :export_cac

    get :swap_intervenant
    get :etats_services
    get :audits
    get :taux_occupation_jours
    get :taux_occupation_salles
    get :nouvelle_saison
    get :notifier_intervenants
    get :creation_cours
    get :audit_cours
    get :liste_surveillants_examens
    get :liste_surveillants_examens_v2
    get :rechercher
    get :rappel_des_cours
    get :rappel_des_examens
    get :acces_intervenants
    get :commandes
    get :commande_fait
    get :order_undone
    get :events
    get :event_done
    get :event_undone
    get :edusign
    # get :synchronisation_edusign
    # get :initialisation_edusign
    get :nouvelle_saison_rh

    post :import_do
    post :creation_cours_do
    post :import_intervenants_do
    post :import_utilisateurs_do
    post :import_etudiants_do
    post :export_do
    post :export_intervenants_do
    post :export_utilisateurs_do
    post :export_etudiants_do
    post :export_formations_do
    post :export_vacations_do
    post :export_etat_liquidatif_collectif_do
    post :export_codir_do
    post :export_cac_do
    post :swap_intervenant_do
    post :taux_occupation_jours_do
    post :taux_occupation_salles_do
    post :nouvelle_saison_create
    post :notifier_intervenants_do
    post :rappel_des_cours_do
    post :rappel_des_examens_do
    post :acces_intervenants_do
    post :edusign_do
    # post :synchronisation_edusign_do
    # post :initialisation_edusign_do
    post :nouvelle_saison_rh_do
  end

  namespace :guide do
    get :index
    get :edusign
  end

  namespace :api, defaults: {format: 'json'} do 
    #   namespace :v1 do 
    #       resources :cours
    #   end 
  
    #   namespace :v2 do 
    #       resources :cours do
    #         collection do
    #           get :in_progress
    #         end
    #       end
    #       resources :etudiants
    #   end 
    
    #   namespace :v3 do 
    #     resources :cours do
    #       collection do
    #         get :in_progress
    #       end
    #     end
    #   end 

    namespace :v4 do 
      resources :cours
    end 
  end 

  resources :alerts
  resources :ouvertures
  resources :agents
  resources :presences do
    member do
      get :valider
      get :rejeter
      get :archiver
    end
    collection do
      post :action
    end
  end

  resources :notes

  resources :vacations, only: %i[ index show edit update ]
  resources :vacation_activites

  resources :attendances
  resources :justificatifs, only: %i[ index show ]

  resources :edusign_logs, only: %i[ index show ]

  resources :sujets do
    member do
      get :deposer_done
      get :envoyer
      get :valider
      get :rejeter
      get :relancer
      get :archiver
      get :imprimer
      patch :deposer
      patch :deposer_admin
    end
  end

  controller :pages do
    get 'mentions_légales', to: 'pages#mentions_légales', as: :mentions_legales
  end

  namespace :admin do
    get :create_new_user
    post :create_new_user_do
  end

  root 'cours#index'

end
