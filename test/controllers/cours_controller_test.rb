require "test_helper"

class CoursControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @env = ENV.to_h
    @exam = Intervenant.create!(nom: "EXAMEN", prenom: "IAE", email: "examen@example.com", status: :Admin, doublon: true)
    ENV["INTERVENANTS_EXAMENS"] = @exam.id.to_s
    sign_in User.create!(nom: "Martin", prénom: "Claire", email: "claire.martin@example.com", password: "1234567890a", role: :gestionnaire)
    travel_to Time.utc(2027, 4, 1, 12)
  end

  teardown { ENV.replace(@env) }

  test "la case « Envoi mail d'invitation dépôt sujet d'examen ? » cochée à la création d'un examen envoie la demande des 60 jours" do
    post cours_url, params: { cour: exam_params, request_exam_paper: 1 }

    cour = Cour.find_by!(nom: "Finance")
    assert_redirected_to cours_url
    assert_enqueued_with job: SujetExamenJob, args: [cour, cour.sujet, 60]
  end

  test "la même case cochée à la modification d'un examen envoie la demande pour ce seul examen" do
    cour = Cour.create!(exam_params)
    Cour.create!(exam_params.merge(nom: "Droit"))

    patch cour_url(cour), params: { cour: { commentaires: "" }, request_exam_paper: 1 }

    assert_redirected_to cours_url
    assert_enqueued_jobs 1, only: SujetExamenJob
    assert_enqueued_with job: SujetExamenJob, args: [cour, cour.reload.sujet, 60]
  end

  test "sans la case, ou pour un cours qui n'est pas un examen, aucune demande ne part" do
    post cours_url, params: { cour: exam_params }
    post cours_url, params: { cour: exam_params.merge(intervenant_id: intervenants(:marie).id), request_exam_paper: 1 }

    assert_equal 2, Cour.where(nom: "Finance").count
    assert_no_enqueued_jobs only: SujetExamenJob
  end

  private

  def exam_params
    { formation_id: formations(:MGEN_2021).id, intervenant_id: @exam.id, intervenant_binome_id: intervenants(:florent).id, nom: "Finance", debut: "2027-06-09 09:00", duree: 2 }
  end
end
