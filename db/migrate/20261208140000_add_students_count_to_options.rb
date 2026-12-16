class AddStudentsCountToOptions < ActiveRecord::Migration[7.2]
  def change
    add_column :options, :students_count, :integer
  end
end
