# encoding: utf-8

class Salle < ApplicationRecord
	include Discard::Model

	audited
	
	has_many :cours

	default_scope { kept }	
	default_scope { order(:bloc, :nom) } 

	scope :ponscarme_et_blocZ , -> { where(bloc: ['P','Z']) }
	# TODO : modifier ou remplacer le scope bureaux_profs en utilisant la fonction "description_ponscarme"
	scope :bureaux_profs, -> { where(nom: ['300','300.A','300.B','301','301.A','301.B','302','302.A','302.B','303','303.A','303.B','304','304.A','304.B','305','305.A','305.B'])}
	scope :salles_non_reservables_intervenants, -> { where(id: ENV.fetch('SALLES_NON_RESERVABLES_INTERVENANTS_IDS', '').split(',').map(&:strip)) }
	scope :occupancy_rate_meeting_rooms, -> { where(id: ENV.fetch('OCCUPANCY_RATE_MEETING_ROOM_IDS', '').split(',').map(&:strip)) }

	validates :nom, :bloc, :places, presence: true
	validates :nom, uniqueness: true

	def self.salles_de_cours
		self.of_type("Salle de cours")
	end

	def self.of_type(type)
		salles_ids = []
		Salle.where(bloc: 'P').each do |salle|
			salles_ids << salle.id if salle.description_formated_for_group_by == type
		end
		return Salle.where(id: salles_ids)
	end

	def self.salles_de_cours_biopark
		Salle.where("LENGTH(nom) = 2").where.not(nom: %w{A8 A20 D7 D8 D9})
	end

	def self.salles_de_cours_du_samedi_biopark
		self.salles_de_cours_biopark.where("nom like 'D%'")
	end

	def nom_places
		self.places.blank? ? self.nom : "#{self.nom} (#{self.places}P)" 
	end

	def nom_places_block_desc
		"#{self.nom}#{" -> #{description_ponscarme}" if self.bloc == "P" && description_ponscarme} (#{self.places}P)"
	end

	def places_manquantes(nbr_etudiants)
		nbr_etudiants - self.places
	end

	def description_ponscarme
		case self.nom
		when "2.1"
			"Salle de cours mobile"
		when "2.2"
			"Salle de cours serpentine"
		when "2.4"
			"Salle de cours tables hautes"
		when /^(\d\.\d+)$/, /^(\w{3}\.\d)$/, "AMPHITHEATRE", "AUDITORIUM", "ARCUEIL", "En ligne", "DIFCAM", "ICP 1", "ICP 2" # Ex: 1.1, 3.12 ou RDJ.1
			"Salle de cours"
		when /^\d\.\w$/ # Ex: 2.A
			"Salle de réunion"
		when /^\d{3}\.?\w*$/ # Ex: 300, 300.A, 302B
			"Bureau enseignant"
		end
	end

	def self.nb_heures_journée
		return 6
	end

	def self.nb_heures_soirée
		return 3
	end

	# Heures d'ouverture cumulées des salles un jour donné : [avant 18h, à partir de 18h]
	def self.opening_hours(date)
		return [0.0, 0.0] if Fermeture.find_by(date: date)
		rooms_by_bloc = reorder(nil).group(:bloc).count
		openings = Ouverture.where(jour: date.wday, bloc: rooms_by_bloc.keys)
		[openings.sum(0.0) { |o| rooms_by_bloc[o.bloc] * o.day_hours }, openings.sum(0.0) { |o| rooms_by_bloc[o.bloc] * o.evening_hours }]
	end

	def self.occupancy_rate(hours, open_hours)
		open_hours.zero? ? 0 : (hours * 100 / open_hours).to_i
	end

	def self.date_déménagement
		return Date.new(2026, 5, 4)
	end

	def self.blocs
		self.all.pluck(:bloc).uniq.sort
	end

	# Retourne le nom des salles zoom
	def self.liste_salles_zoom
		["ZOOM 1", "ZOOM 2"]
	end

	def self.for_select
		self.all
				.group_by{|s| s.description_formated_for_group_by }
				# Transform_values permet de modifier la valeur de chaque clé (valeur représentant une liste de salles) en map [nom_places_block_desc, id, data]
				.transform_values { |salles| 
					salles.map { |salle| 
						[salle.nom_places_block_desc, salle.id, { data: { places: salle.places, bloc: salle.bloc } }] 
					} 
				}
	end

	def self.sorted_by_type
		types = ["Salle de cours", "Salle de réunion", "Bureau enseignant", "Accueil"]
		self.all.sort_by.with_index { |salle, i| [types.index(salle.description_formated_for_group_by) || types.size, salle.bloc, salle.nom == "En ligne" ? -1 : i] }
	end

	# Retourne la description appropriée pour le group_by
	def description_formated_for_group_by
		description = self.description_ponscarme

		if /^Salle de cours.*$/.match(description)
			"Salle de cours"
		else
			description || "Accueil"
		end
	end

	def self.salles_fusions_ids
		self.where.not(salle_fusion: nil).pluck(:salle_fusion_id).uniq
	end
end
