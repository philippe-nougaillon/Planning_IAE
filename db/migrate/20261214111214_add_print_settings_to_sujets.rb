class AddPrintSettingsToSujets < ActiveRecord::Migration[7.2]
  def change
    add_column :sujets, :a3, :boolean, default: false
    add_column :sujets, :recto_verso, :boolean, default: false
    add_reference :sujets, :user, foreign_key: true
  end
end
