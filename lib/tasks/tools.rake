namespace :tools do

  desc "Import images intervenants"
  task import_imgs: :environment do
    site_url = "https://www.iae-paris.com/sites/default/files/styles/360x265/public/"
    Intervenant.where(status: ['PR', 'PAST', 'MCF'], photo: nil).each do |intervenant|
      image_found = false
      puts intervenant.nom
      if intervenant.nom.include?('_') or intervenant.nom.include?(' ')
        puts 'SKIP'
        puts '* ' * 20 
        next
      end

      2023.downto(2020).each do |year|
        puts year

        result = 12.downto(1).each do |month|
          puts month
          img_url = "#{site_url}#{year}-#{month.to_s.rjust(2, '0')}/#{intervenant.nom.humanize}.png"
          res = Net::HTTP.get_response(URI.parse(img_url))
          if res.code.to_i >= 200 && res.code.to_i < 400
            image_found = true
            puts 'IMAGE TROUVEE'
            intervenant.update(photo: img_url)
            break
          end
        end

        break if image_found
      end
      puts '---' * 20
    end
  end

  desc "Informer des nouvelles commandes (traiteur)"
  task :informer_commandes, [:enregistrer] => :environment do |task, args|
    unless Fermeture.where(date: Date.today).any?
      @cours = Cour.where("DATE(debut) = ?", Date.today + 7.days).joins(:options).where(options: {catégorie: :commande})
      if @cours.any?
        ToolsMailer.with(cours: @cours).rappel_commandes.deliver_now
      end
    end
  end

  desc "Informer la logistique des cours (logistique à prévoir) et des évènements (ADS supplémentaire) en salle trop petite dans deux jours ouvrés"
  task notify_room_too_small: :environment do
    # Un dimanche ou un jour de fermeture, le jour visé a déjà été traité par le dernier jour ouvré
    next if Fermeture.closed?(Date.today)

    date = (Date.today + 1.day..).lazy.reject { |day| Fermeture.closed?(day) }.first(2).last
    bookings = Cour.confirmé.joins(:salle).where("DATE(cours.debut) = ?", date).order(:debut)

    cours = bookings.select(&:manque_de_places?)
    if cours.any?
      title = "[PLANNING] Logistique à prévoir le #{I18n.l(date, format: :long).squish}"
      mailer_response = ToolsMailer.with(cours: cours, title: title).room_too_small.deliver_now
      MailLog.create(user_id: 0, message_id: mailer_response.message_id, to: "logistique@iae.pantheonsorbonne.fr", subject: "Logistique à prévoir", title: title)
    end

    events = bookings.select { |cour| cour.options.any?(&:extra_security_agent?) }
    if events.any?
      title = "[PLANNING] Prévoir un ADS supplémentaire le #{I18n.l(date, format: :long).squish}"
      mailer_response = ToolsMailer.with(cours: events, title: title).extra_security_agent.deliver_now
      MailLog.create(user_id: 0, message_id: mailer_response.message_id, to: "logistique@iae.pantheonsorbonne.fr", subject: "ADS supplémentaire", title: title)
    end
  end

  desc "Test solid_queue (à checker en parallèle sur /jobs)"
  task test_solid_queue: :environment do
    puts "START TASK - " * 10
    SolidQueueJob.perform_later
    puts "END TASK - " * 10
  end

end