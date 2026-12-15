require "test_helper"
require "rake"

class NotifyRoomTooSmallTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("tools:notify_room_too_small")
    %i[mardi mercredi].each { |day| Ouverture.create!(bloc: "B", jour: day, début: "08:00", fin: "22:00") }
    Fermeture.create!(nom: "Pont", date: "2021-11-22")
    @room = Salle.create!(nom: "B12", bloc: "B", places: 40)
    @formation = Formation.create!(user: users(:thomas), nom: "Master Finance", abrg: "MF", nbr_heures: 100, nbr_etudiants: 45)
  end

  test "le vendredi, un mail liste les cours confirmés et un autre les évènements en salle trop petite du mardi, dimanche et fermeture du lundi sautés" do
    course = Cour.create!(formation: @formation, nom: "Comptabilité", intervenant: intervenants(:florent), salle: @room, debut: "2021-11-23 09:00", duree: 3)
    event_course = Cour.create!(formation: formations(:Master_CGAO), nom: "Cérémonie", intervenant: intervenants(:christophe), salle: @room, debut: "2021-11-23 14:00", duree: 2)
    Option.create!(cour: event_course, user: users(:thomas), catégorie: :event, description: "Remise des diplômes", students_count: 60)
    Cour.create!(formation: formations(:Master_CGAO), intervenant: intervenants(:marie), salle: @room, debut: "2021-11-23 17:00", duree: 2)
    Cour.create!(formation: @formation, intervenant: intervenants(:marie), salle: @room, debut: "2021-11-23 20:00", duree: 2, etat: :reporté)

    assert_emails(2) { run_task_on(19) }

    courses_mail, events_mail = ActionMailer::Base.deliveries.last(2)
    assert_equal "[PLANNING] Logistique à prévoir le mardi 23 novembre 2021", courses_mail.subject
    assert_includes text(courses_mail), "Il y a une logistique à prévoir pour le mardi 23 novembre 2021"
    assert_includes text(courses_mail), "De 09h00 à 12h00 Salle : B12 (40 place.s) 45 étudiant.s : manque 5 place.s Formation : Master Finance Intitulé : Comptabilité Intervenant : Dubois Florent"
    assert_not_includes text(courses_mail), "Binôme"
    assert_not_includes text(courses_mail), "Commentaires"
    assert_not_includes text(courses_mail), "14h00"
    assert_not_includes text(courses_mail), "ADS"
    assert_equal({ "Voir les détails du cours" => "http://www.example.com/cours/#{course.id}" }, links(courses_mail))

    assert_equal "[PLANNING] Prévoir un ADS supplémentaire le mardi 23 novembre 2021", events_mail.subject
    assert_includes text(events_mail), "Veuillez prévoir un ADS supplémentaire pour le mardi 23 novembre 2021"
    assert_includes text(events_mail), "De 14h00 à 16h00 Salle : B12 (40 place.s) Évènement de 60 étudiant.s : manque 20 place.s Remise des diplômes Formation : Master CGAO - JB 2021/2022 Intitulé : Cérémonie Intervenant : Dupont Christophe"
    assert_not_includes text(events_mail), "Binôme"
    assert_not_includes text(events_mail), "Commentaires"
    assert_not_includes text(events_mail), "09h00"
    assert_equal({ "Voir tous les évènements" => "http://www.example.com/tools/events" }, links(events_mail))

    [courses_mail, events_mail].each do |mail|
      assert_equal ["logistique@iae.pantheonsorbonne.fr"], mail.to
      assert_not_includes text(mail), "17h00"
      assert_not_includes text(mail), "20h00"
      assert_equal mail.subject, MailLog.find_by(message_id: mail.message_id).title
    end
  end

  test "une réservation dont la formation et l'évènement dépassent la salle est dans les deux mails, chacun avec son seul motif" do
    course = Cour.create!(formation: @formation, nom: "Cérémonie", intervenant: intervenants(:florent), intervenant_binome: intervenants(:marie), commentaires: "Prévoir des rallonges", salle: @room, debut: "2021-11-23 09:00", duree: 3)
    Option.create!(cour: course, user: users(:thomas), catégorie: :event, description: "Remise des diplômes", students_count: 60)

    assert_emails(2) { run_task_on(19) }

    courses_mail, events_mail = ActionMailer::Base.deliveries.last(2)
    assert_includes text(courses_mail), "Salle : B12 (40 place.s) 45 étudiant.s : manque 5 place.s Formation : Master Finance"
    assert_includes text(events_mail), "Salle : B12 (40 place.s) Évènement de 60 étudiant.s : manque 20 place.s Remise des diplômes Formation : Master Finance Intitulé : Cérémonie Intervenant : Dubois Florent Binôme : #{intervenants(:marie).nom_prenom} Commentaires : Prévoir des rallonges"
  end

  test "le mail des cours précise l'UE d'un cours sans nom, le binôme et les commentaires" do
    @formation.unites.create!(code: 3, nom: "Fiscalité")
    Cour.create!(formation: @formation, code_ue: 3, intervenant: intervenants(:florent), intervenant_binome: intervenants(:marie), commentaires: "Prévoir des rallonges", salle: @room, debut: "2021-11-23 09:00", duree: 3)

    assert_emails(1) { run_task_on(19) }

    assert_includes text(ActionMailer::Base.deliveries.last), "Intitulé : UE:3 Fiscalité Intervenant : Dubois Florent Binôme : #{intervenants(:marie).nom_prenom} Commentaires : Prévoir des rallonges"
  end

  test "seul le mail ADS part quand seul un évènement dépasse la salle" do
    event_course = Cour.create!(formation: formations(:Master_CGAO), intervenant: intervenants(:christophe), salle: @room, debut: "2021-11-23 14:00", duree: 2)
    Option.create!(cour: event_course, user: users(:thomas), catégorie: :event, description: "Remise des diplômes", students_count: 60)

    assert_emails(1) { run_task_on(19) }

    assert_equal "[PLANNING] Prévoir un ADS supplémentaire le mardi 23 novembre 2021", ActionMailer::Base.deliveries.last.subject
  end

  test "le samedi annonce le seul mercredi, le dimanche et le jour de fermeture qui suivent ne l'annoncent pas une deuxième fois" do
    Cour.create!(formation: @formation, intervenant: intervenants(:florent), salle: @room, debut: "2021-11-23 09:00", duree: 3)
    Cour.create!(formation: @formation, intervenant: intervenants(:florent), salle: @room, debut: "2021-11-24 14:00", duree: 3)

    assert_emails(1) { run_task_on(20) }

    mail = ActionMailer::Base.deliveries.last
    assert_equal "[PLANNING] Logistique à prévoir le mercredi 24 novembre 2021", mail.subject
    assert_includes text(mail), "De 14h00 à 17h00"
    assert_not_includes text(mail), "09h00"
    assert_no_emails { run_task_on(21) }
    assert_no_emails { run_task_on(22) }
  end

  test "aucun mail quand toutes les salles du jour visé sont assez grandes" do
    Cour.create!(formation: formations(:Master_CGAO), intervenant: intervenants(:florent), salle: @room, debut: "2021-11-23 09:00", duree: 3)

    assert_no_emails { run_task_on(19) }
  end

  private

  def run_task_on(day)
    travel_to(Time.utc(2021, 11, day, 12)) { Rake::Task["tools:notify_room_too_small"].execute }
  end

  def text(mail)
    Nokogiri::HTML(mail.html_part.body.to_s).text.squish
  end

  def links(mail)
    Nokogiri::HTML(mail.html_part.body.to_s).css("a").to_h { |link| [link.text, link["href"]] }
  end
end
