class Fermeture < ApplicationRecord
	
	audited

	validates :date, :nom, presence: true
	validates :date, uniqueness: true

	def self.closed?(date)
		date.sunday? || exists?(date: date)
	end
	
	#default_scope { order('updated_at DESC, date DESC') } 

end
