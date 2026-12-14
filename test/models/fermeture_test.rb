require "test_helper"

class FermetureTest < ActiveSupport::TestCase
  
  test "une fermeture a quelques champs obligatoires" do
    fermeture = Fermeture.new
    assert fermeture.invalid?
    assert fermeture.errors[:date].any?
    assert fermeture.errors[:nom].any?
  end

  test "la fermeture doit être créée si elle a des attributs valides" do
    fermeture_fete_nationale_2021 = fermetures(:fete_nationale_2021)
    assert fermeture_fete_nationale_2021.valid?
  end

  test "le bâtiment est fermé un dimanche ou à une date de fermeture, ouvert un samedi" do
    assert Fermeture.closed?(Date.new(2021, 7, 11))
    assert Fermeture.closed?(fermetures(:fete_nationale_2021).date)
    assert_not Fermeture.closed?(Date.new(2021, 7, 10))
  end

end
