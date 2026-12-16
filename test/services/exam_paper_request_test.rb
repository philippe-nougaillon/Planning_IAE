require "test_helper"
require "rake"

class ExamPaperRequestTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    ActionMailer::Base.deliveries.clear
    @env = ENV.to_h
    @exam, @retake, @tiers_temps = %w[IAE RATTRAPAGE TIERS-TEMPS].map do |first_name|
      Intervenant.create!(nom: "EXAMEN", prenom: first_name, email: "#{first_name.downcase}@example.com", status: :Admin, doublon: true)
    end
    ENV["INTERVENANTS_EXAMENS"] = [@exam, @retake, @tiers_temps].map(&:id).join(",")
    ENV["INTERVENANT_EXAMEN_ID"] = @exam.id.to_s
    ENV["INTERVENANT_EXAMEN_RATTRAPRAGE_ID"] = @retake.id.to_s
    ENV["INTERVENANT_EXAMEN_TIERS_TEMPS_ID"] = @tiers_temps.id.to_s
  end

  teardown { ENV.replace(@env) }

  test "un jour de relance, les examens de même début, même binôme et même nom partagent un sujet et une seule demande" do
    first = exam
    second = exam(formation: formations(:Master_CGAO))
    exam(nom: "Droit")
    exam(intervenant_binome: intervenants(:christophe))
    exam(debut: "2027-06-09 14:00")

    assert_difference("Sujet.count", 4) { request_papers }

    assert_equal first.reload.sujet, second.reload.sujet
    assert_enqueued_jobs 4, only: SujetExamenJob
    assert_enqueued_with job: SujetExamenJob, args: [first, first.sujet, 60]
  end

  test "un tiers-temps rejoint l'examen d'un autre type de la même formation, du même binôme, du même nom et du même jour, même à une autre heure" do
    tiers_temps = exam(@tiers_temps, debut: "2027-06-09 08:00")
    retake = exam(@retake)

    assert_difference("Sujet.count", 1) { request_papers }

    assert_equal retake.reload.sujet, tiers_temps.reload.sujet
    assert_enqueued_jobs 1, only: SujetExamenJob
    assert_enqueued_with job: SujetExamenJob, args: [retake, retake.sujet, 60]
  end

  test "les espaces en début et en fin de nom n'empêchent ni le regroupement des examens ni la liaison d'un tiers-temps" do
    first = exam(nom: " Finance")
    second = exam(formation: formations(:Master_CGAO), nom: "Finance  ")
    tiers_temps = exam(@tiers_temps, debut: "2027-06-09 08:00", nom: "Finance ")

    assert_difference("Sujet.count", 1) { request_papers }

    assert_equal [first.reload.sujet] * 2, [second, tiers_temps].map { |cour| cour.reload.sujet }
    assert_enqueued_jobs 1, only: SujetExamenJob
  end

  test "les majuscules du nom n'empêchent ni le regroupement des examens ni la liaison d'un tiers-temps" do
    first = exam(nom: "Économie générale")
    second = exam(formation: formations(:Master_CGAO), nom: "ÉCONOMIE GÉNÉRALE")
    tiers_temps = exam(@tiers_temps, debut: "2027-06-09 08:00", nom: "économie Générale")

    assert_difference("Sujet.count", 1) { request_papers }

    assert_equal [first.reload.sujet] * 2, [second, tiers_temps].map { |cour| cour.reload.sujet }
    assert_enqueued_jobs 1, only: SujetExamenJob
  end

  test "les accents du nom n'empêchent ni le regroupement des examens ni la liaison d'un tiers-temps" do
    first = exam(nom: "Économie générale")
    second = exam(formation: formations(:Master_CGAO), nom: "Economie generale")
    tiers_temps = exam(@tiers_temps, debut: "2027-06-09 08:00", nom: "ECONOMIE GÉNÉRALE")

    assert_difference("Sujet.count", 1) { request_papers }

    assert_equal [first.reload.sujet] * 2, [second, tiers_temps].map { |cour| cour.reload.sujet }
  end

  test "un tiers-temps rejoint l'examen de la même UE malgré un autre nom, pas celui du même nom d'une autre UE" do
    same_name = exam(nom: "Finance", code_ue: 3, debut: "2027-06-09 08:00")
    same_unit = exam(nom: "Finance d'entreprise", code_ue: 4)
    tiers_temps = exam(@tiers_temps, nom: "Finance", code_ue: 4, debut: "2027-06-09 14:00")

    assert_difference("Sujet.count", 2) { request_papers }

    assert_equal same_unit.reload.sujet, tiers_temps.reload.sujet
    assert_not_equal same_name.reload.sujet, tiers_temps.sujet
  end

  test "un tiers-temps rejoint l'examen du même nom quand l'UE manque d'un côté, même si un seul des deux est en e-learning" do
    without_unit = exam(elearning: true)
    tiers_temps = exam(@tiers_temps, code_ue: 4, debut: "2027-06-09 14:00")
    unit_only_on_exam = exam(@retake, nom: "Droit", code_ue: 3)
    other_tiers_temps = exam(@tiers_temps, nom: "Droit", debut: "2027-06-09 14:00")

    assert_difference("Sujet.count", 2) { request_papers }

    assert_equal without_unit.reload.sujet, tiers_temps.reload.sujet
    assert_equal unit_only_on_exam.reload.sujet, other_tiers_temps.reload.sujet
  end

  test "sans nom, un tiers-temps rejoint l'examen de la même UE, pas celui d'une autre UE" do
    [3, 4].each { |code| Unite.create!(formation: formations(:MGEN_2021), code: code, nom: "UE #{code}") }
    other_unit = exam(nom: "", code_ue: 3, debut: "2027-06-09 08:00")
    same_unit = exam(@retake, nom: "", code_ue: 4)
    tiers_temps = exam(@tiers_temps, nom: nil, code_ue: 4, debut: "2027-06-09 14:00")

    assert_difference("Sujet.count", 2) { request_papers }

    assert_equal same_unit.reload.sujet, tiers_temps.reload.sujet
    assert_not_equal other_unit.reload.sujet, tiers_temps.sujet
  end

  test "un tiers-temps reste seul quand la formation, le binôme, le nom ou le jour diffère de ceux de l'examen" do
    exam
    exam(@tiers_temps, formation: formations(:Master_CGAO))
    exam(@tiers_temps, intervenant_binome: intervenants(:christophe))
    exam(@tiers_temps, nom: "Droit")
    other_day = exam(@tiers_temps, debut: "2027-05-10 09:00")

    assert_difference("Sujet.count", 5) { request_papers }

    assert_enqueued_jobs 5, only: SujetExamenJob
    assert_enqueued_with job: SujetExamenJob, args: [other_day, other_day.reload.sujet, 30]
  end

  test "sans intervenant en binôme, un examen et un tiers-temps n'ont ni sujet ni demande, et les autres examens sont traités" do
    unpaired = [exam(intervenant_binome: nil), exam(@tiers_temps, intervenant_binome: nil)]
    exam(nom: "Droit")

    assert_difference("Sujet.count", 1) do
      perform_enqueued_jobs(only: SujetExamenJob) { request_papers }
    end

    assert_equal [nil, nil], unpaired.map { |cour| cour.reload.sujet_id }
    assert_equal [[intervenants(:florent).email]], paper_requests.map(&:to)
  end

  test "une demande déjà partie n'est plus relancée une fois le binôme retiré de l'examen" do
    cour = exam
    request_papers
    cour.update!(intervenant_binome: nil)

    assert_no_enqueued_jobs(only: SujetExamenJob) { request_papers(30) }
  end

  test "un sujet commun n'est pas relancé quand son premier cours n'a plus de binôme" do
    first = exam
    exam(formation: formations(:Master_CGAO))
    request_papers
    first.update!(intervenant_binome: nil)

    assert_no_enqueued_jobs(only: SujetExamenJob) { request_papers(30) }
  end

  test "la demande part à 60, 30, 20, 10, 7, 5 et 3 jours de l'examen, pas les autres jours" do
    cour = exam

    assert_no_enqueued_jobs(only: SujetExamenJob) { [61, 59, 4, 0].each { |days| request_papers(days) } }
    assert_nil cour.reload.sujet

    [60, 30, 20, 10, 7, 5, 3].each do |days|
      request_papers(days)
      assert_enqueued_with job: SujetExamenJob, args: [cour, cour.reload.sujet, days]
    end
    assert_enqueued_jobs 7, only: SujetExamenJob
  end

  test "la demande arrive au binôme, puis chaque relance fait avancer l'état du sujet" do
    cour = exam

    perform_enqueued_jobs(only: SujetExamenJob) { [60, 30, 3].each { |days| request_papers(days) } }

    assert_equal [[intervenants(:florent).email]] * 3, paper_requests.map(&:to)
    assert_equal [
      "[PLANNING] Demande SUJET pour EXAMEN du mercredi 9 juin 2027",
      "RAPPEL 1 > [PLANNING] Demande SUJET pour EXAMEN du mercredi 9 juin 2027",
      "DERNIÈRE RELANCE - RAPPEL 6 > [PLANNING] Demande SUJET pour EXAMEN du mercredi 9 juin 2027"
    ], paper_requests.map { |mail| mail.subject.squish }
    assert_equal Sujet::RELANCE2, cour.reload.sujet.workflow_state
  end

  test "le groupe garde le sujet le plus avancé, qui n'est pas redemandé une fois déposé" do
    tiers_temps = exam(@tiers_temps, debut: "2027-06-09 08:00", sujet: Sujet.create!)
    cour = exam(sujet: Sujet.create!(workflow_state: Sujet::DEPOSE))

    assert_no_enqueued_jobs(only: SujetExamenJob) { request_papers }

    assert_equal cour.sujet, tiers_temps.reload.sujet
  end

  test "depuis un cours, la demande des 60 jours part pour son seul groupe, quel que soit le jour" do
    cour = exam
    tiers_temps = exam(@tiers_temps, debut: "2027-06-09 14:00")
    other = exam(nom: "Droit")

    assert_enqueued_jobs(1, only: SujetExamenJob) { request_papers(45, cour) }

    assert_enqueued_with job: SujetExamenJob, args: [cour, cour.reload.sujet, 60]
    assert_equal cour.sujet, tiers_temps.reload.sujet
    assert_nil other.reload.sujet
  end

  test "depuis un examen sans binôme ou depuis un cours qui n'est pas un examen, rien n'est demandé" do
    exam

    assert_no_difference("Sujet.count") do
      assert_no_enqueued_jobs(only: SujetExamenJob) do
        [exam(intervenant_binome: nil, nom: "Droit"), cours(:cours_management_commercial)].each { |cour| request_papers(60, cour) }
      end
    end
  end

  test "la tâche examen:rappel_examen_intervenant envoie les demandes du jour" do
    cour = exam
    Rails.application.load_tasks unless Rake::Task.task_defined?("examen:rappel_examen_intervenant")

    travel_to(Time.utc(2027, 4, 10, 12)) { Rake::Task["examen:rappel_examen_intervenant"].execute }

    assert_enqueued_with job: SujetExamenJob, args: [cour, cour.reload.sujet, 60]
  end

  private

  def exam(intervenant = @exam, **attributes)
    Cour.create!(formation: formations(:MGEN_2021), intervenant: intervenant, intervenant_binome: intervenants(:florent), nom: "Finance", debut: "2027-06-09 09:00", duree: 2, **attributes)
  end

  def request_papers(days_before_exam = 60, cour = nil)
    travel_to(Time.utc(2027, 6, 9, 12) - days_before_exam.days) { ExamPaperRequest.call(cour) }
  end

  def paper_requests
    ActionMailer::Base.deliveries.select { |mail| mail.subject.include?("Demande SUJET") }
  end
end
