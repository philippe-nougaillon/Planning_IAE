class ToolsMailer < ApplicationMailer

  def nouvelle_commande
    @cour = params[:cour]
    @option = params[:option]
    mail(to: "logistique@iae.pantheonsorbonne.fr", 
         subject: params[:title]).tap do |message|
          message.mailgun_options = {
            "tag" => ["logistique@iae.pantheonsorbonne.fr", @option.event? ? "nouvel_évènement" : "nouvelle_commande"]
          }
    end
  end

  def commande_modifiée
    @cour = params[:cour]
    @option = params[:option]
    @old_commentaires = params[:old_commentaires]
    @old_user = params[:old_user]
    mail(to: "logistique@iae.pantheonsorbonne.fr", 
      subject: params[:title]).tap do |message|
      message.mailgun_options = {
        "tag" => ["logistique@iae.pantheonsorbonne.fr", @option.event? ? "évènement_modifié" : "commande_modifiée"]
      }
    end
  end

  def commande_supprimée
    @cour = params[:cour]
    @option = params[:option]
    @old_commentaires = params[:old_commentaires]
    mail(to: "logistique@iae.pantheonsorbonne.fr", 
      subject: params[:title]).tap do |message|
      message.mailgun_options = {
        "tag" => ["logistique@iae.pantheonsorbonne.fr", @option.event? ? "évènement_supprimé" : "commande_supprimée"]
      }
    end
  end

  def rappel_commandes
    @cours = params[:cours]
    mail(to: "logistique@iae.pantheonsorbonne.fr", 
      subject:"[PLANNING] Rappel des commandes").tap do |message|
      message.mailgun_options = {
        "tag" => ["logistique@iae.pantheonsorbonne.fr", "rappel_commandes"]
      }
    end
  end

  def room_too_small
    @cours = params[:cours]
    mail(to: "logistique@iae.pantheonsorbonne.fr",
      subject: params[:title]).tap do |message|
      message.mailgun_options = {
        "tag" => ["logistique@iae.pantheonsorbonne.fr", "logistique_à_prévoir"]
      }
    end
  end

  def extra_security_agent
    @cours = params[:cours]
    mail(to: "logistique@iae.pantheonsorbonne.fr",
      subject: params[:title]).tap do |message|
      message.mailgun_options = {
        "tag" => ["logistique@iae.pantheonsorbonne.fr", "ads_supplémentaire"]
      }
    end
  end

  def nouvelle_fusion
    @cour = params[:cour]
    mail(to: params[:to], subject: params[:title]).tap do |message|
          message.mailgun_options = {
            "tag" => ["logistique@iae.pantheonsorbonne.fr", "nouvelle_fusion"]
          }
    end
  end

end
