class InvitsController < ApplicationController
  skip_before_action :authenticate_user!, only: %i[show validation valider rejeter]
  before_action :set_invit, only: %i[ show edit update destroy relancer valider rejeter confirmer archiver validation]
  before_action :is_user_authorized

  # GET /invits or /invits.json
  def index
    params[:sort_by] ||= 'Date'
    params[:start_date] ||= Date.today.to_s if params[:cours_id].blank?

    @invits = Invit.all
    unless current_user.id == ENV["SUPER_ADMIN_ID"].to_i || current_user.administrateur?
      @invits = Invit
                  .where(user_id: current_user.id)
                  .or(Invit.where(cour_id: Cour.where(formation_id: Formation.where(user_id: current_user.id).select(:id)).select(:id)))
      @invits = @invits.or(Invit.surveillance) if current_user.exam_staff?
      @invits = @invits.where.not("invits.workflow_state = 'non_retenue'")
    end

    unless params[:formation].blank?
      @invits = @invits.joins(:formation).where("formations.id = ?", params[:formation])
    end

    unless params[:intervenant].blank?
      @invits = @invits.where(intervenant_id: params[:intervenant])
    end

    unless params[:start_date].blank?
      @invits = @invits.joins(:cour).where("DATE(cours.debut) >= ?", params[:start_date])
    end

    unless params[:workflow_state].blank?
      @invits = @invits.where("invits.workflow_state = ?", params[:workflow_state].to_s.downcase)
    end

    unless params[:sort_by].blank?
      @invits = @invits.order(:updated_at) if params[:sort_by] == 'MàJ'
      @invits = @invits.joins(:cour).reorder('cours.debut, invits.cour_id') if params[:sort_by] == 'Date'
    end

    unless params[:archive].blank?
      @invits = @invits.where("invits.workflow_state = 'non_retenue'")   
    end

    unless params[:cours_id].blank?
      @invits = @invits.where(cour_id: params[:cours_id].to_i)
    end

    unless params[:categorie].blank?
      @invits = @invits.where(categorie: params[:categorie].to_i)

      # Filtre par les workflows pour la catégorie surveillance
      if !params[:tout] && params[:categorie] == "1" # Surveillance
        @invits = @invits.where(workflow_state: ["disponible", "pas_disponible", "confirmée", "non_retenue"])
      end
    end

    @formations = Formation.not_archived.where(id: @invits.joins(:formation).pluck("formations.id").uniq).ordered
    @intervenants = Intervenant.where(id: @invits.pluck(:intervenant_id).uniq)
    @invits = @invits.paginate(page: params[:page], per_page: 20)
  end

  # GET /invits/1 or /invits/1.json
  def show
    @jour = @invit.cour.debut.to_date
    @cours = @invit.intervenant.cours.where("DATE(cours.debut) = ?", @jour)
  end

  # GET /invits/new
  def new
    @invit = Invit.new
  end

  # GET /invits/1/edit
  def edit
  end

  # POST /invits or /invits.json
  def create
    @invit = Invit.new(invit_params)

    respond_to do |format|
      if @invit.save
        format.html { redirect_to @invit, notice: "L'invitation a bien été créée." }
        format.json { render :show, status: :created, location: @invit }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @invit.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /invits/1 or /invits/1.json
  def update
    respond_to do |format|
      if @invit.update(invit_params)
        format.html { redirect_to @invit, notice: "L'invitation a bien été modifiée." }
        format.json { render :show, status: :ok, location: @invit }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @invit.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /invits/1 or /invits/1.json
  def destroy
    #@invit.destroy
    respond_to do |format|
      format.html { redirect_to invits_path, notice: "L'invitation a bien été supprimée." }
      format.json { head :no_content }
    end
  end
  
  def action
    if params[:invits_id].blank?
      return redirect_to invits_path, alert: "Aucune invitation sélectionnée, il ne s'est rien passé"
    end

    invits = Invit.where(id: params[:invits_id].keys)
    count = 0
    erreurs = []

    case params[:action_name]
    when "Relancer"
      invits.each do |invit|
        if invit.can_relancer? 
          #TODO : check à faire : la relance ne se fait probablement pas, et la mettre dans un mail_log (c.f. invits.rake)
          invit.relancer! 
          count += 1
        end
      end
    when "Confirmer"
      invits.each do |invit|
        if invit.can_confirmer?
          ok, message = confirmer_invit(invit)
          if ok
            count += 1
          else
            erreurs << message
          end
        end
      end
    when "Archiver"
      invits.each do |invit| 
        if invit.can_archiver?
          invit.archiver!
          count += 1
        end 
      end
    when "Supprimer"
      invits.each do |invit| 
        invit.destroy
        count += 1
      end
    end
    flash[:notice] = "#{count} invitation.s modifiée.s"
    flash[:alert] = erreurs.join(" ") if erreurs.any?

    redirect_to invits_path
  end


  # 
  # WORKFLOW
  # 
  
  # def envoyer
  #   @invit.envoyer!
  #   redirect_to invits_path, notice: "Un email va être envoyé à l'intervenant"
  # end

  def relancer
    @invit.relancer!
    if @invit.surveillance?
      title = "[IAE-PARIS] RELANCE SURVEILLANCE D'EXAMEN"
      mailer_response = InvitMailer.with(intervenant: @invit.intervenant, invits: [@invit], title: title).surveillance_follow_up.deliver_now
    else
      title = "[PLANNING] Proposition de créneaux pour placer vos cours #{ @invit.cour.formation.nom } à l’IAE Paris-Sorbonne"
      mailer_response = InvitMailer.with(invit: @invit, title: title).envoyer_invitation.deliver_now
    end
    MailLog.create(user_id: current_user.id, message_id: mailer_response.message_id, to: @invit.intervenant.email, subject: "Relance", title: title)
    redirect_to invits_path, notice: "Invitation relancée avec succès."
  end

  def valider
    if @invit.valid?
      if @invit.can_valider?
        @invit.valider!
        notifier_examens_si_besoin(@invit)
        flash[:notice] = "Invitation mise à jour avec succès."
      elsif @invit.disponible?
        flash[:alert] = "L'invitation est déjà validée"
      else
        flash[:alert] = "L'invitation ne peux plus être validée"
      end
    else
      flash[:alert] = "L'invitation est invalide. Elle ne peut donc pas être modifiée"
    end

    redirect_to request.referrer || root_path
  end

  def rejeter
    if @invit.valid?
      if @invit.can_rejeter?
        @invit.rejeter!
        notifier_examens_si_besoin(@invit)
        flash[:notice] = "Invitation mise à jour avec succès."
      elsif @invit.pas_disponible?
        flash[:alert] = "L'invitation est déjà rejetée"
      else
        flash[:alert] = "L'invitation ne peux plus être rejetée"
      end
    else
      flash[:alert] = "L'invitation est invalide. Elle ne peut donc pas être modifiée"
    end

    redirect_to request.referrer || root_path
  end

  def confirmer
    ok, message = confirmer_invit(@invit)
    flash[ok ? :notice : :alert] = message
    redirect_to invits_path
  end

  def validation
    @invit.update(reponse: params[:reponse])
    case params[:commit]
    when 'Disponible'
      @invit.valider!
      notifier_examens_si_besoin(@invit)
      flash[:notice] = "Invitation mise à jour avec succès."
    when 'Pas disponible'
      @invit.rejeter!
      notifier_examens_si_besoin(@invit)
      flash[:notice] = "Invitation mise à jour avec succès."
    end
    redirect_to invitations_intervenant_path(@invit.intervenant)
  end

  def archiver
    @invit.archiver!
    redirect_to invits_path, notice: 'Invitation archivée'
  end

  private
    # Use callbacks to share common setup or constraints between actions.
    def set_invit
      @invit = Invit.find_by(slug: params[:id])
    end

    # Only allow a list of trusted parameters through.
    def invit_params
      params.require(:invit).permit(:cour_id, :intervenant_id, :msg, :workflow_state)
    end

    def is_user_authorized
      authorize Invit
    end

    # Pour les invitations de surveillance d'examen, notifie le service des examens
    # (ENV["EXAMEN_MAIL"]) de la réponse du surveillant (disponible / pas disponible).
    def notifier_examens_si_besoin(invit)
      return unless (invit.cour.examen? || invit.surveillance?) && ENV["EXAMEN_MAIL"].present?

      title = "[PLANNING] Réponse de surveillance : #{ invit.intervenant.nom_prenom } - #{ I18n.l invit.cour.debut, format: :long }"
      mailer_response = InvitMailer.with(invit: invit, title: title).informer_examens.deliver_now
      MailLog.create(user_id: current_user&.id || 0, message_id: mailer_response.message_id, to: ENV["EXAMEN_MAIL"], subject: "Réponse surveillant", title: title)
    end

    def confirmer_invit(invit)
      cours = invit.cour

      # Cas des examens : on n'affecte pas le surveillant comme intervenant du cours,
      # on l'ajoute comme option "surveillance" au cours. Plusieurs surveillants peuvent
      # être confirmés, on ne ferme donc pas les autres invitations en cours.
      if cours.examen? || invit.surveillance?
        option = cours.options.build(catégorie: :surveillance_2,
                                     intervenant: invit.intervenant,
                                     user_id: current_user.id)
        if option.save
          invit.confirmer!
          title = "[IAE-PARIS] SURVEILLANCES D'EXAMEN du #{ I18n.l cours.debut, format: :long }"
          mailer_response = InvitMailer.with(invit: invit, title: title).confirmation_surveillance.deliver_now
          MailLog.create(user_id: current_user.id, message_id: mailer_response.message_id, to: invit.intervenant.email, subject: "Confirmation surveillance", title: title)
          [true, "Invitation confirmée. Surveillant ajouté au cours et mail de confirmation envoyé."]
        else
          [false, "Le surveillant #{ invit.intervenant.nom_prenom } n'a pas pu être ajouté. #{ option.errors.full_messages.to_sentence }"]
        end
      else
        cours.intervenant = invit.intervenant
        cours.code_ue = (invit.ue ? Unite.find(invit.ue).code : nil)
        cours.nom = invit.nom
        cours.valid?
        if cours.errors.full_messages == ["Cours a des invitations en cours !"]
          invit.confirmer!
          Invit.where(cour_id: invit.cour_id).where.not(id: invit.id).each do |autre_invit|
            autre_invit.archiver!
          end
          cours.save(validate: false)
          [true, "Invitation confirmée. Intervenant affecté."]
        else
          [false, "L'intervenant n'a pas pu être modifié. #{ cours.errors.full_messages }"]
        end
      end
    end
end
