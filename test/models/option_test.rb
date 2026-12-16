require "test_helper"

class OptionTest < ActiveSupport::TestCase

  test "un évènement de plus d'étudiants que de places dans la salle demande un ADS supplémentaire" do
    assert event(31, Salle.new(places: 30)).extra_security_agent?
  end

  test "un évènement qui tient dans la salle ne demande pas d'ADS supplémentaire, même au-delà de 90 étudiants" do
    assert_not event(30, Salle.new(places: 30)).extra_security_agent?
    assert_not event(95, Salle.new(places: 100)).extra_security_agent?
  end

  test "un évènement sans nombre d'étudiants, en bloc Z ou sans salle ne demande pas d'ADS supplémentaire" do
    assert_not event(nil, Salle.new(places: 30)).extra_security_agent?
    assert_not event(31, Salle.new(places: 30, bloc: "Z")).extra_security_agent?
    assert_not event(31, nil).extra_security_agent?
  end

  test "une commande ne demande pas d'ADS supplémentaire" do
    assert_not Option.new(catégorie: :commande, students_count: 31, cour: Cour.new(salle: Salle.new(places: 30))).extra_security_agent?
  end

  private

  def event(students_count, room)
    Option.new(catégorie: :event, students_count: students_count, cour: Cour.new(salle: room))
  end
end
