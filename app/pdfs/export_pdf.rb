class ExportPdf
    include Prawn::View
    include ActionView::Helpers::NumberHelper
  
    # Taille et orientation du document par défaut
    # def document
    #     @document ||= Prawn::Document.new(page_size: 'A4', page_layout: :landscape)
    # end

    def initialize(options = {})
        super()
        @document = Prawn::Document.new(options)
        self.font_families.update("OpenSans" => {
            :normal => Rails.root.join("vendor/assets/fonts/Open_Sans/static/OpenSans/OpenSans-Regular.ttf"),
            :italic => Rails.root.join("vendor/assets/fonts/Open_Sans/static/OpenSans/OpenSans-Italic.ttf"),
            :bold => Rails.root.join("vendor/assets/fonts/Open_Sans/static/OpenSans/OpenSans-Bold.ttf"),
            :bold_italic => Rails.root.join("vendor/assets/fonts/Open_Sans/static/OpenSans/OpenSans-BoldItalic.ttf")
        })

        @margin_down = 15
        @image_path =  "#{Rails.root}/app/assets/images/"
    end

    def export_liste_des_cours(cours, show_comments = false)
        data = [ ['Formation/Date', 'Heure', 'Durée', 'Intervenant', 'Binôme', 'UE', 'Intitulé', 'Obs'] ]
  
        formation = nil
        cours.includes(:intervenant, :formation).each do | c |
          if c.formation != formation
            data += [ ["<b><i><color rgb='6495ED'><font size='9'>#{c.formation.nom}</font></color></i></b>"] ]
            formation = c.formation
          end
          data += [ generate_liste_des_cours_cell(c, show_comments) ]
        end
  
        font "Courier"
        font_size 8
        table(data, 
                  header: true, 
                  column_widths: [130, 40, 40, 100, 90, 25, 90, 25], 
                  cell_style: { :inline_format => true })
  
  
        move_down 30
        font_size 6
        text "Liste au #{I18n.l(Date.today, format: :long)}"
    end
  
    def generate_liste_des_cours_cell(c, show_comments)
        [
          I18n.l(c.debut.to_date, format: :long),
          "#{I18n.l(c.debut, format: :heures_min)} #{I18n.l(c.fin, format: :heures_min)}",
          "#{"%1.2f" % c.duree} h", 
          c.intervenant.nom_prenom,
          c.intervenant_binome.try(:nom_prenom),
          c.try(:ue),
          "<font size='7'>#{c.nom_ou_ue}</font>",
          show_comments ? "<font size='6'>#{c.commentaires}</font>" : ''
        ] 
    end
  
    def export_etats_de_services(cours, intervenants, start_date, end_date, is_cours_showed, is_vacations_showed, is_responsabilites_showed)
        intervenant = intervenants.first

        if is_cours_showed
            cours_ids = cours.where(intervenant: intervenant)
                            .where("hors_service_statutaire IS NOT TRUE")
                            .joins(:formation)
                            .pluck(:id)
                            .flatten

            cours_ids << cours
                            .where(intervenant_binome: intervenant)
                            .where("hors_service_statutaire IS NOT TRUE")
                            .joins(:formation)
                            .pluck(:id)
                            .flatten
            
            cumul_eotp, cumul_eotp_durée = {}, {}
        end
        
        if is_vacations_showed
            vacations = intervenant.vacations.where("date BETWEEN ? AND ?", start_date, end_date)
        end

        if is_responsabilites_showed
            responsabilites = intervenant.responsabilites.where("debut BETWEEN ? AND ?", start_date, end_date)
        end
        
        cumul_hetd = cumul_vacations = cumul_resps = cumul_tarif = cumul_duree = 0 
        nbr_heures_statutaire = intervenant.nbr_heures_statutaire || 0


        image "#{@image_path}/logo@100.png", :height => 40, :position => :center
        move_down @margin_down

        font "Helvetica"
        text "Etat liquidatif des vacations d'enseignements", size: 18
        font_size 10
        text "Décrets 87-889 du 29/10/1987 et 88-994 du 18/10/88 - CAR du 05/12/2023"
        text "Centre de coût 7322GRH"
        move_down @margin_down

        text intervenant.nom_prenom
        text "Du #{I18n.l(start_date.to_date)} au #{I18n.l(end_date.to_date)}"
        move_down @margin_down

        data = [ ['Code','Dest. fi.','Date','Heure','Formation','Intitulé','Durée','CM/TD','Taux','HETD','Montant'] ]

        if is_cours_showed
            # Cours 
            cours_ids.flatten.each do |id|
                c = Cour.find(id)
                cumul_duree += c.duree 
        
                if c.imputable?
                    cumul_hetd += c.duree.to_f * c.HETD
                    montant_service = c.montant_service.round(2)
                    cumul_tarif += montant_service
                    formation = Formation.find(c.formation_id)
                    eotp = formation.code_analytique_avec_indice(c.debut)
                    cumul_eotp.keys.include?(eotp) ? cumul_eotp[eotp] += montant_service : cumul_eotp[eotp] = montant_service
                    cumul_eotp_durée.keys.include?(eotp) ? cumul_eotp_durée[eotp] += c.duree : cumul_eotp_durée[eotp] = c.duree
                end
        
                formation = Formation.find(c.formation_id)

                data += [ [
                    formation.code_analytique_avec_indice(c.debut),
                    formation.code_analytique.include?('DISTR') ? "101PAIE" : "102PAIE",
                    I18n.l(c.debut.to_date),
                    c.debut.strftime("%k:%M"),
                    formation.abrg,
                    "#{c.ue} #{c.nom_ou_ue}",
                    c.duree.to_f,
                    formation.nomtauxtd,
                    c.taux_td,
                    c.HETD,
                    number_to_currency(montant_service)
                ] ]
            end    

            # Sous-total des Cours
            data += [ [   
                "<i><b>#{ cours_ids.flatten.count } cours au total</i></b>",
                nil, nil, nil, nil, nil,
                cumul_duree,
                nil, nil,
                cumul_hetd,
                "<b>#{number_to_currency(cumul_tarif)}</b>"
            ] ]
        end

        if is_vacations_showed
            # Vacations
            vacations.each_with_index do | vacation, index |
                if vacation.vacation_activite
                    intitulé = vacation.vacation_activite.nom
                    tarif = vacation.vacation_activite.vacation_activite_tarifs.find_by(statut: VacationActiviteTarif.statuts[vacation.intervenant.status])
                    if tarif && tarif.forfait_hetd
                        cumul_hetd += tarif.forfait_hetd
                    end
                end
                cumul_vacations += vacation.montant || 0

                formation = Formation.find(vacation.formation_id) 
                
                data += [ [
                    formation.code_analytique_avec_indice(vacation.date),
                    formation.code_analytique.include?('DISTR') ? "101PAIE" : "102PAIE",
                    I18n.l(vacation.date),
                    nil,
                    formation.nom,
                    intitulé || vacation.titre,
                    vacation.qte,
                    nil, nil,
                    vacation.forfaithtd,
                    number_to_currency(vacation.montant)
                ] ] 
        
                if index == vacations.size - 1
                    data += [ [
                        "<b><i>#{vacations.size} vacation.s au total</i></b>",
                        nil, nil, nil, nil, nil, nil, nil, nil, nil,  
                        "<b>#{number_to_currency(cumul_vacations)}</b>"
                    ] ]
                end
            end
        end

        if is_responsabilites_showed
            # Responsabilités
            responsabilites.each_with_index do |resp, index|
                montant_responsabilite = (resp.heures * Cour.Tarif).round(2)
                cumul_resps += montant_responsabilite
                cumul_hetd += resp.heures

                data += [ [
                    resp.formation.code_analytique_avec_indice(resp.debut),
                    resp.formation.code_analytique.include?('DISTR') ? "101PAIE" : "102PAIE",
                    I18n.l(resp.debut),
                    nil,
                    resp.formation.nom,
                    resp.titre,
                    resp.heures,
                    'TD', 
                    Cour.Tarif,
                    nil,
                    number_to_currency(montant_responsabilite)
                    ] ]

                if index == responsabilites.size - 1
                    data += [ [
                        "<i><b>#{ responsabilites.count } #{ responsabilites.count > 1 ? 'responsabilités' : 'responsabilité' } au total</i></b>",
                        nil, nil, nil, nil, nil,
                        nil,
                        nil, nil, nil,
                        "<b>#{ number_to_currency(cumul_resps) }</b>"
                        ] ]
                end
            end
        end

        # Grand TOTAL
        s = nil
        if nbr_heures_statutaire > 0
            s = "#{nbr_heures_statutaire} h statutaire.s"
            if (nbr_heures_statutaire > 0) && (cumul_hetd >= nbr_heures_statutaire)
                s += "Dépassement: #{cumul_hetd - nbr_heures_statutaire} h"
            end
        end

        data += [ ["<b><i>TOTAL </i></b>", nil, nil, nil, nil, s, nil, nil, nil, nil, "<b>#{number_to_currency(cumul_resps + cumul_vacations + cumul_tarif)}</b>"] ]

        # Générer la Table
        font_size 7
        table(data, header: true, 
                column_widths: {0 => 105, 1 => 40, 2 => 50, 3 => 30, 4=> 70, 6 => 30, 7 => 35, 8 => 35, 9 => 30, 10 => 50},
                row_colors: ["F0F0F0", "FFFFFF"]) do | table | 
                    table.cells.style(inline_format: true, border_width: 1, border_color: 'C0C0C0')
                    table.column(6..10).style(:align => :right)
                end

                move_down @margin_down
                
        if is_cours_showed
            # Tableau récap par code OTP
            data = [ ['Code EOTP', 'Total services', 'Nbr heures de cours' ]]    

            cumul_eotp.each do |eotp|
                data += [ [
                    eotp.first,
                    eotp.last,
                    cumul_eotp_durée[eotp.first].to_f,
                ] ]
            end

            table data, header: true, row_colors: ["F0F0F0", "FFFFFF"] do 
                column(1..2).style(:align => :right)
                cells.style(inline_format: true, border_width: 1, border_color: 'C0C0C0')
            end

            move_down @margin_down
        end

        font "Helvetica"
        font_size 10

        text "Fait à Paris le #{I18n.l(Date.today)}", style: :italic
        move_down @margin_down

        # Todo: Mettre dans une variable la signature
        y_position = cursor
        bounding_box([0, y_position], :width => 250, :height => 100) do
            text "Directeur/Directrice de l'IAE Paris-Sorbonne", size: 8
        end
        bounding_box([250, y_position], :width => 250, :height => 100) do
            text "Chef/ Cheffe de service", size: 8 
        end    
        
    end

    def export_vacations_administratives(examens, start_date, end_date, surveillant)
        taux_horaire = Cour.taux_horaire_vacation
        is_vacataire = false

        if agent = Agent.find_by(nom: surveillant.split('-').first, prénom: surveillant.split('-').last)
            taux_horaire = case agent.catégorie
                            when "A"
                                22.17
                            when "B"
                                14.41
                            when "C"
                                11.07
                            end
        end

        image "#{@image_path}/logo@100.png", :height => 40, :position => :center
        move_down @margin_down

        font "Helvetica"
        if agent
            text "Demande de paiement de vacations accessoires", size: 18
        else
            text "Vacations administratives", size: 18
        end

        font_size 10

        if agent
            text "Décret n°2003-1009 du 16/10/2003 relatif aux vacations susceptibles d’être allouées aux personnels"
            text "accomplissant des activités accessoires dans certains établissements d’enseignement supérieur"
        else
            text "Décret n°2024-951 du 23/10/2024 relatif au relèvement du salaire minimum de croissance"
        end
        move_down @margin_down

        text surveillant
        move_down @margin_down
        text "Du #{I18n.l(start_date.to_date)} au #{I18n.l(end_date.to_date)}"

        move_down @margin_down

        # Tableau récap par code OTP
        data = [ ['N°', 'Date', 'Type', 'Formation', 'Centre de coût', 'Destination financière', 'EOTP', 'Total heures' ]]    

        font_size 7
 
        cumul_durée = 0
        index = 0
 
        examens.each do | exam |
            exam.commentaires.split('[').each do |item|
                unless item.blank? 
                    surveillant_item = item.gsub(']', '').delete("\r\n\\")
                    if surveillant_item == surveillant
                        is_vacataire = exam.has_intervenant_vacataire?
                        index += 1
                        durée = exam.duree + (is_vacataire ? 0 : 1)
                        cumul_durée += durée
                        data += [[ index,
                                    I18n.l(exam.debut.to_date, format: :long) + ' ' + I18n.l(exam.debut, format: :heures_min) + '-' + I18n.l(exam.fin, format: :heures_min),
                                    is_vacataire ? "Vacataire" : "Surveillance Examen",
                                    exam.formation.nom_promo,
                                    '7322GRH',
                                    (exam.formation.diplome.upcase == 'LICENCE' ? '101PAIE' : exam.has_intervenant_vacataire? ? '115PAIE' : '102PAIE'),
                                    exam.formation.code_analytique_avec_indice(exam.debut).gsub('HCO','VAC'),
                                    durée 
                                ]]
                    end
                end
            end
        end

        data += [[nil, nil, nil, nil, nil, nil, "Total heures :", "<b>#{ cumul_durée }</b>" ]]

        data += [[nil, nil, nil,
                    "Taux horaire en vigueur au 01/01/2026 :", 
                    "#{ taux_horaire } €",
                    nil,
                    "<b>Total brut :</b>",
                    "<b>#{ cumul_durée * taux_horaire } €</b>"]]

        # Corps de table
        table data, 
            header: true, 
            column_widths: {0 => 20, 1 => 110, 2 => 50, 3 => 135, 4 => 50, 5 => 50, 6 => 85, 7 => 40},
            row_colors: ["F0F0F0", "FFFFFF"] do 
                column(6).style(:align => :right)
                cells.style(inline_format: true, border_width: 1, border_color: 'C0C0C0')
            end
    
        move_down @margin_down

        # FOOTER
        font "Helvetica"
        font_size 10

        text "Fait à Paris le #{I18n.l(Date.today)}", style: :italic
        move_down @margin_down

        y_position = cursor
        if agent
            bounding_box([0, y_position], :width => 166, :height => 100) do
                text "L'agent"
            end
            bounding_box([166, y_position], :width => 166, :height => 100) do
                text "Le supérieur hiérarchique,"
                text "pour accord"
            end
            bounding_box([333, y_position], :width => 166, :height => 100) do
                text "Le responsable du service concerné"
                text "par la vacation, pour accord"
            end
        else
            # Todo: Mettre dans une variable la signature
            bounding_box([0, y_position], :width => 250, :height => 100) do
                text "Directeur/Directrice de l'IAE Paris-Sorbonne", size: 8
            end
            bounding_box([250, y_position], :width => 250, :height => 100) do
                text is_vacataire ? "" : "Chef/ Cheffe de service", size: 8 
            end
        end

    end

    def export_vacations_administratives_v2(examens, start_date, end_date, surveillant)
        taux_horaire = Cour.taux_horaire_vacation
        is_vacataire = false

        if agent = Agent.find_by(nom: surveillant.split('-').first, prénom: surveillant.split('-').last)
            taux_horaire = case agent.catégorie
                            when "A"
                                22.17
                            when "B"
                                14.41
                            when "C"
                                11.07
                            end
        end

        image "#{@image_path}/logo@100.png", :height => 40, :position => :center
        move_down @margin_down

        font "Helvetica"
        if agent
            text "Demande de paiement de vacations accessoires", size: 18
        else
            text "Vacations administratives", size: 18
        end

        font_size 10

        if agent
            text "Décret n°2003-1009 du 16/10/2003 relatif aux vacations susceptibles d’être allouées aux personnels"
            text "accomplissant des activités accessoires dans certains établissements d’enseignement supérieur"
        else
            text "Décret n°2024-951 du 23/10/2024 relatif au relèvement du salaire minimum de croissance"
        end
        move_down @margin_down

        text surveillant
        move_down @margin_down
        text "Du #{I18n.l(start_date.to_date)} au #{I18n.l(end_date.to_date)}"

        move_down @margin_down

        # Tableau récap par code OTP
        data = [ ['N°', 'Date', 'Type', 'Formation', 'Centre de coût', 'Destination financière', 'EOTP', 'Total heures' ]]    

        font_size 7
 
        cumul_durée = 0
        index = 0
 
        examens.each do | exam |
            exam.noms_surveillants.each do |surveillant_item|
                if surveillant_item == surveillant
                    is_vacataire = exam.has_intervenant_vacataire?
                    index += 1
                    durée = exam.duree + (is_vacataire ? 0 : 1)
                    cumul_durée += durée
                    data += [[ index,
                                I18n.l(exam.debut.to_date, format: :long) + ' ' + I18n.l(exam.debut, format: :heures_min) + '-' + I18n.l(exam.fin, format: :heures_min),
                                is_vacataire ? "Vacataire" : "Surveillance Examen",
                                exam.formation.nom_promo,
                                '7322GRH',
                                (exam.formation.diplome.upcase == 'LICENCE' ? '101PAIE' : exam.has_intervenant_vacataire? ? '115PAIE' : '102PAIE'),
                                exam.formation.code_analytique_avec_indice(exam.debut).gsub('HCO','VAC'),
                                durée
                            ]]
                end
            end
        end

        data += [[nil, nil, nil, nil, nil, nil, "Total heures :", "<b>#{ cumul_durée }</b>" ]]

        data += [[nil, nil, nil,
                    "Taux horaire en vigueur au 01/01/2026 :", 
                    "#{ taux_horaire } €",
                    nil,
                    "<b>Total brut :</b>",
                    "<b>#{ cumul_durée * taux_horaire } €</b>"]]

        # Corps de table
        table data, 
            header: true, 
            column_widths: {0 => 20, 1 => 110, 2 => 50, 3 => 135, 4 => 50, 5 => 50, 6 => 85, 7 => 40},
            row_colors: ["F0F0F0", "FFFFFF"] do 
                column(6).style(:align => :right)
                cells.style(inline_format: true, border_width: 1, border_color: 'C0C0C0')
            end
    
        move_down @margin_down

        # FOOTER
        font "Helvetica"
        font_size 10

        text "Fait à Paris le #{I18n.l(Date.today)}", style: :italic
        move_down @margin_down

        y_position = cursor
        if agent
            bounding_box([0, y_position], :width => 166, :height => 100) do
                text "L'agent"
            end
            bounding_box([166, y_position], :width => 166, :height => 100) do
                text "Le supérieur hiérarchique,"
                text "pour accord"
            end
            bounding_box([333, y_position], :width => 166, :height => 100) do
                text "Le responsable du service concerné"
                text "par la vacation, pour accord"
            end
        else
            # Todo: Mettre dans une variable la signature
            bounding_box([0, y_position], :width => 250, :height => 100) do
                text "Directeur/Directrice de l'IAE Paris-Sorbonne", size: 8
            end
            bounding_box([250, y_position], :width => 250, :height => 100) do
                text is_vacataire ? "" : "Chef/ Cheffe de service", size: 8 
            end
        end

    end

    def generate_feuille_emargement(cours, étudiants_id, étudiants_en_rattrapage_ids, table)
        font "OpenSans"

        cours.each_with_index do |cour, index|
            font_size 14

            y_position = cursor
            bounding_box([0, y_position], :width => 270) do
                image "#{@image_path}/logo@100.png", :width => 200
            end
            bounding_box([270, y_position], :width => 270) do
                move_down @margin_down
                text cour.formation.nom, style: :bold, align: :right
            end

            move_down @margin_down * 2
            text "ÉMARGEMENT", size: 16, style: :bold, align: :center

            font_size 12

            move_down @margin_down
            y_position = cursor
            bounding_box([0, y_position], :width => 250, :height => 100) do
                text "Date : #{I18n.l(cour.debut.to_date)}", style: :bold
            end
            bounding_box([250, y_position], :width => 250, :height => 100) do
                
                text "Horaire : #{I18n.l(cour.debut, format: :heures_min)} - #{I18n.l(cour.fin, format: :heures_min)}", style: :bold

            end
            move_down @margin_down
            text "Enseignant : #{cour.intervenant.nom_prenom}", style: :bold
            move_down @margin_down
            text "UE : #{cour.code_ue} - #{cour.nom_ou_ue}", style: :bold
            move_down @margin_down
            text "Signature :", style: :bold
            move_down @margin_down
            text "IMPORTANT : les données collectées par cette feuille d’émargement sont de nature à permettre la justification des heures effectuées dans le cadre de la formation.", size: 10, align: :center

            examen_étudiants_ids = cour.formation.etudiants.where(id: étudiants_id).order(:nom, :prénom).pluck(:id)

            if examen = cour.examen?
                if table
                    data = [ ['<i>NOM PRÉNOM</i>', 'Table n°', '<i>SIGNATURE DÉBUT ÉPREUVE</i>', '<i>SIGNATURE REMISE COPIE</i>'] ]
                else
                    data = [ ['<i>NOM PRÉNOM</i>', '<i>SIGNATURE DÉBUT ÉPREUVE</i>', '<i>SIGNATURE REMISE COPIE</i>'] ]
                end
                (0..examen_étudiants_ids.length - 1).each do |index|
                    etudiant = Etudiant.find(examen_étudiants_ids[index])
                    row = ["<b>#{etudiant.nom.upcase}</b> #{etudiant.prénom.humanize}"]
                    row += ["#{etudiant.table.zero? ? '' : etudiant.table}"] if table
                    row += [Array.new(2)]
                    data += [row.flatten]
                end
            else
                data = [ ['<i>NOM PRÉNOM</i>', '<i>SIGNATURE</i>', '<i>NOM PRÉNOM</i>', '<i>SIGNATURE</i>'] ]
                (0..examen_étudiants_ids.length - 1).step(2).each do |index|
                    etudiant = Etudiant.find(examen_étudiants_ids[index])
                    if index < examen_étudiants_ids.length - 1
                        next_etudiant = Etudiant.find(examen_étudiants_ids[index + 1])
                    end
                    data += [ [
                        "<b>#{etudiant.nom.upcase}</b> #{etudiant.prénom.humanize}",
                        nil,
                        next_etudiant ? "<b>#{next_etudiant.nom.upcase}</b> #{next_etudiant.prénom.humanize}" : nil,
                        nil
                    ]
                    ]
                end
            end

            move_down @margin_down

            font_size 10
            table(data, 
                header: true,
                column_widths: examen ? (table ? [160, 60, 160, 160] : [180,180,180]) : [150, 120, 150, 120] ,
                cell_style: { :inline_format => true, height: 35 }) do
                    column(1).style(:align => :center) if table
                end

            if étudiants_en_rattrapage_ids
                # Code à modifier s'il faut prendre en compte les cours non-examen
                start_new_page
                text "AUTRES ÉTUDIANTS", size: 16, style: :bold, align: :center
                move_down @margin_down

                if table
                    data = [ ['<i>NOM PRÉNOM</i>', 'Table n°', '<i>SIGNATURE DÉBUT ÉPREUVE</i>', '<i>SIGNATURE REMISE COPIE</i>'] ]
                else
                    data = [ ['<i>NOM PRÉNOM</i>', '<i>SIGNATURE DÉBUT ÉPREUVE</i>', '<i>SIGNATURE REMISE COPIE</i>'] ]
                end
                (0..étudiants_en_rattrapage_ids.length - 1).each do |index|
                    etudiant = Etudiant.find(étudiants_en_rattrapage_ids[index])
                    row = ["<b>#{etudiant.nom.upcase}</b> #{etudiant.prénom.humanize} <br>#{etudiant.formation.nom}"]
                    row += ["#{etudiant.table.zero? ? '' : etudiant.table}"] if table
                    row += [Array.new(2)]
                    data += [row.flatten]
                end

                table(data, 
                header: true,
                column_widths: table ? [160, 60, 160, 160] : [180,180,180],
                cell_style: { :inline_format => true, height: 40 }) do
                    column(1).style(:align => :center) if table
                end
            end

            start_new_page unless index == cours.size - 1
        end
    end

    def pochette_examen(cours, étudiants_count, papier, calculatrice, ordi_tablette, téléphone, dictionnaire)
        font "OpenSans"
        
        cours.each_with_index do |cour, index|
            if cour.noms_surveillants.any?
                surveillants = cour.noms_surveillants.join(', ').gsub(/[-]/, ' ')
            elsif !cour.commentaires.blank?
                surveillants = cour.commentaires.scan(/\[([^\]]+)\]/).flatten.join(', ').gsub(/[-]/, ' ')
            else
                surveillants = ""
            end

            surveillants.split(', ').each do |surveillant|
                #1ère page
                image "#{@image_path}/logo_iae_2.png", :height => 60

                move_down @margin_down * 2

                infos = [ ["<b><color rgb='E68824'>EMARGEMENT POUR SURVEILLANCE D’#{cour.type_examen.upcase}</color></b> \n <color rgb='032E4D'>(Exemplaire à conserver par le surveillant)</color>"] ]
                table(infos, cell_style: {inline_format: true, border_color: "E68824", align: :center})

                move_down @margin_down * 2
                text "<color rgb='032E4D'>NOM – Prénom du surveillant : <b>#{surveillant}</b></color>", inline_format: true


                move_down @margin_down * 2

                data = [ ["<color rgb='032E4D'>Date</color>", "<color rgb='032E4D'><b>#{I18n.l(cour.debut.to_date)}</b></color>"],
                        ["<color rgb='032E4D'>Formation</color>","<color rgb='032E4D'><b>#{cour.formation.nom}</b></color>"],
                        ["<color rgb='032E4D'>#{cour.type_examen}</color>","<color rgb='032E4D'><b>UE#{cour.code_ue} - #{cour.nom_ou_ue} / #{cour.intervenant_binome.try(:nom_prenom)}</b></color>"],
                        ["<color rgb='032E4D'>Horaires de surveillance </color>","<color rgb='032E4D'><b>#{cour.debut.strftime('%Hh%M')}-#{cour.fin.strftime('%Hh%M')}</b></color>"],
                        ["<color rgb='032E4D'>Nbre d'heures rémunérées</color>","<color rgb='032E4D'><b>#{cour.duree + 1} heure.s</b></color>"]
                    ]

                table(data, 
                    header: true, 
                    column_widths: [150, 350], 
                    row_colors: ["FFEAD5", "FFFFFF"],
                    cell_style: { inline_format: true},
                    position: :center)

                move_down @margin_down * 3
                data2 = [ ["<color rgb='032E4D'>Cadre réservé au \n<b>Surveillant</b></color>"], ["<color rgb='032E4D'>Date :  ………/………/……………… \n\n Signature : \n\n\n\n\n\n\n\n\n\n</color>"]]
                    table(data2, 
                        header: true, 
                        column_widths: [300],
                        cell_style: { inline_format: true, width: 300, align: :center, color: "032E4D"},
                        position: :center)

                # 2ème page
                start_new_page

                image "#{@image_path}/logo_iae_2.png", :height => 60

                move_down @margin_down * 4

                infos = [ ["<color rgb='E68824'><b>EMARGEMENT POUR SURVEILLANCE D’#{cour.type_examen.upcase}</b></color> \n<color rgb='032E4D'> (Exemplaire à remettre à l’Administration)</color>"] ]
                table(infos, cell_style: {inline_format: true, border_color: "E68824", align: :center})

                move_down @margin_down

                text "<color rgb='032E4D'>NOM – Prénom du surveillant : <b>#{surveillant}</b></color>", inline_format: true

                move_down @margin_down

                table(data, 
                    header: true, 
                    column_widths: [150, 350], 
                    row_colors: ["FFEAD5", "FFFFFF"],
                    cell_style: { inline_format: true},
                    position: :center)

                move_down @margin_down * 3

                data3 = [ ["<color rgb='032E4D'>Cadre réservé au \n<b>Surveillant</b></color>", "<color rgb='032E4D'>Cadre réservé à \n<b>l’Administration</b></color>"]]
                data3 += [ ["<color rgb='032E4D'>\n\nDate :  ………/………/……………… \n\n Signature : \n\n\n\n\n\n\n</color>", "<color rgb='032E4D'>\n\nSaisie dans l’Outil Planning le \n\n\n ………/………/……………… \n\n\n\n\n\n</color>"] ]

                move_down @margin_down
                table(data3, 
                    header: true, 
                    column_widths: [250, 250],
                    cell_style: { inline_format: true, align: :center},
                    position: :center)

                start_new_page
            end

            # 3ème page
            image "#{@image_path}/logo@100.png", :height => 60, position: :center

            move_down @margin_down * 2
            

            infos = [ ["<color rgb='E68824'><b>PROCÈS-VERBAL DE DÉROULEMENT D’#{cour.type_examen.upcase}</b></color>"] ]
            table(infos, cell_style: {inline_format: true, width: 540, border_color: "E68824", align: :center})

            move_down @margin_down *2

            text "<color rgb='032E4D'><b>UE#{cour.code_ue} #{cour.nom_ou_ue}</b></color>",inline_format: true, size: 16

            move_down @margin_down 

            text "<color rgb='032E4D'><u>Pour tous problèmes importants durant l’#{cour.type_examen.downcase}, contacter le responsable(s) de l’UE</u> :</color>", inline_format: true
            text "<color rgb='032E4D'><b>#{Intervenant.find_by(id: cour.intervenant_binome_id).try(:prenom_nom)} (tel: #{Intervenant.find_by(id: cour.intervenant_binome_id).try(:téléphone_mobile)})</b></color>", inline_format: true

            move_down @margin_down

            table([ ["<color rgb='032E4D'>•</color>", "<color rgb='032E4D'><b>Formation : #{cour.formation.nom}</b></color>"],
                ["<color rgb='032E4D'>•</color>", "<color rgb='032E4D'><b>Date : #{I18n.l(cour.debut.to_date)}</b></color>"],
                ["<color rgb='032E4D'>•</color>", "<color rgb='032E4D'><b>Horaires : #{cour.debut.strftime('%Hh%M')}-#{cour.fin.strftime('%Hh%M')}</b></color>"],
                ["<color rgb='032E4D'>•</color>", "<color rgb='032E4D'><b>Salle : #{cour.salle.try(:nom) }</b></color>"] ],
                cell_style: { borders: [], inline_format: true })
            move_down @margin_down / 2
            table([ ["<color rgb='032E4D'>•</color>", "<color rgb='032E4D'><b>Nombre d’étudiants convoqués : #{étudiants_count}</b></color>"],
                    ["<color rgb='032E4D'>•</color>", "<color rgb='032E4D'>Nombre de copies rendues : ....................................</color>"] ],
                    cell_style: { borders: [], inline_format: true })
            move_down @margin_down / 2
            table([ ["<color rgb='032E4D'>•</color>", "<color rgb='032E4D'><b>Nom(s) du/des surveillant(s) : #{surveillants}</b></color>"] ],
            cell_style: { borders: [], inline_format: true })

            move_down @margin_down * 2

            text "<color rgb='032E4D'><b><u>COMPTE-RENDU DU DÉROULEMENT DE L’#{cour.type_examen.upcase}</u></b></color>", inline_format: true, align: :center

            text "[_]  <color rgb='032E4D'><b>R. A. S.</b></color>", inline_format: true
            text "[_]  <color rgb='032E4D'><b>INCIDENT</b></color>", inline_format: true

            move_down @margin_down

            text "<color rgb='032E4D'><b>Dans ce dernier cas,</b> indiquez ci-après les observations ou incidents constatés pendant l’#{cour.type_examen.downcase} :</color>", inline_format: true

            move_down @margin_down * 6

            y_position = cursor
            bounding_box([20, y_position], :width => 150) do
                text "<color rgb='032E4D'>Signature(s) surveillant(es)</color>", inline_format: true
            end
            bounding_box([350, y_position], :width => 190) do
                text "<color rgb='032E4D'>Signature de l’étudiant impliqué \ndans l’incident, le cas échéant</color>", inline_format: true
            end    

            # 4ème page
            start_new_page(layout: :landscape)

            text "<color rgb='032E4D'><b>#{cour.formation.nom}</b></color>", inline_format: true, align: :center, size: 32

            move_down @margin_down * 2

            text "<color rgb='032E4D'><u>Surveillant.e.s :</u></color>", inline_format: true, size: 24
            text "<color rgb='032E4D'><b>#{surveillants}</b></color>", inline_format: true, size: 24
            move_down @margin_down
            text "<color rgb='032E4D'>#{cour.type_examen} <b>UE#{cour.code_ue} #{cour.nom_ou_ue} - #{cour.intervenant_binome.try(:nom_prenom)}</b></color>", inline_format: true, size: 24
            text "<color rgb='032E4D'>Le <b>#{I18n.l(cour.debut.to_date)}</b></color>", inline_format: true, size: 24
            text "<color rgb='032E4D'>De <b>#{cour.debut.strftime('%Hh%M')} à #{cour.fin.strftime('%Hh%M')}</b></color>", inline_format: true, size: 24
            text "<color rgb='032E4D'>Salle <b>#{cour.salle.try(:nom)}</b></color>", inline_format: true, size: 24
            text "<color rgb='032E4D'>Nombre étudiants convoqués <b>#{étudiants_count}</b></color>", inline_format: true, size: 24
            text "<color rgb='032E4D'>Nombre copies : </color>", inline_format: true, size: 24

            move_down @margin_down * 2
            text "<color rgb='FF0000'>=>   <b><u>En fin d’épreuve</u>, merci de remettre l’enveloppe contenant les copies à l’accueil.</b></color>", inline_format: true, size: 24

            # 5ème page
            start_new_page(layout: :portrait)

            image "#{@image_path}/logo_iae_2.png", :height => 60

            move_down @margin_down * 4

            text "<color rgb='032E4D'><b>UE#{cour.code_ue} #{cour.nom_ou_ue}</b></color>", inline_format: true, size: 16
            text "<color rgb='032E4D'><b>#{cour.type_examen} du #{I18n.l(cour.debut.to_date)}</b></color>", inline_format: true, size: 16

            move_down @margin_down * 3

            text "<color rgb='E68824'><b>#{cour.formation.nom}</b></color>", inline_format: true, size: 16
            text "<color rgb='E68824'>#{'Formation en apprentissage' if cour.formation.apprentissage}</b></color>", inline_format: true, size: 16
            move_down @margin_down * 2
            text "<color rgb='032E4D'>Enseignant : #{Intervenant.find_by(id: cour.intervenant_binome_id).try(:nom_prenom)}</color>", inline_format: true
            move_down @margin_down
            text "<color rgb='032E4D'>Durée : #{cour.duree}h (#{cour.duree + 1}h pour le tiers temps)</color>", inline_format: true
            move_down @margin_down

            move_down @margin_down
            consignes(papier, calculatrice, ordi_tablette, téléphone, dictionnaire)

            # 6ème page (étudiant)
            start_new_page

            image "#{@image_path}/logo_iae_2.png", :height => 60

            move_down @margin_down * 4

            text "<color rgb='032E4D'><b>UE#{cour.code_ue} #{cour.nom_ou_ue}</b></color>", inline_format: true, size: 16
            text "<color rgb='032E4D'><b>#{cour.type_examen} du #{I18n.l(cour.debut.to_date)}</b></color>", inline_format: true, size: 16

            move_down @margin_down * 2
            text "<color rgb='032E4D'><i>Merci d’indiquer votre numéro étudiant : .......................</i></color>", inline_format: true, size: 16

            move_down @margin_down * 2

            text "<color rgb='E68824'><b>#{cour.formation.nom}</b></color>", inline_format: true, size: 16
            text "<color rgb='E68824'>#{'Formation en apprentissage' if cour.formation.apprentissage}</b></color>", inline_format: true, size: 16
            move_down @margin_down * 2
            text "<color rgb='032E4D'>Enseignant : #{Intervenant.find_by(id: cour.intervenant_binome_id).try(:nom_prenom)}</color>", inline_format: true, size: 16
            move_down @margin_down
            text "<color rgb='032E4D'>Durée : #{cour.duree}h</color>", inline_format: true
            move_down @margin_down
            consignes(papier, calculatrice, ordi_tablette, téléphone, dictionnaire)
        end
    end

    def convocation(cour, étudiant, papier, calculatrice, ordi_tablette, téléphone, dictionnaire, commentaires)
        is_examen_rattrapage = cour.intervenant_id == ENV["INTERVENANT_EXAMEN_RATTRAPRAGE_ID"].to_i

        font "OpenSans"

        image "#{@image_path}/logo_iae_2.png", :height => 60, :position => :center
        move_down @margin_down * 3
        text "<color rgb='032E4D'><b>#{cour.formation.nom.upcase}</b></color>", inline_format: true, size: 16, style: :bold, align: :center
        move_down @margin_down
        text "<color rgb='E68824'><b>Convocation #{is_examen_rattrapage ? 'Examen rattrapage' : 'aux Examens'}</b></color>", inline_format: true, size: 24, align: :center

        move_down @margin_down * 2
        y_position = cursor
        bounding_box([100, y_position], :width => 190, :height => 25) do
            text "<color rgb='032E4D'><b>Nom : #{étudiant.nom}</b></color>", inline_format: true, size: 16
        end
        bounding_box([350, y_position], :width => 190, :height => 25) do
            text "<color rgb='032E4D'><b>Prénom : #{étudiant.prénom}</b></color>", inline_format: true, size: 16
        end
        if étudiant.table && !étudiant.table.zero?
            text "<color rgb='032E4D'><b>Table n° #{étudiant.table}</b></color>", inline_format: true, size: 16, align: :center
        end

        move_down @margin_down * 2
        text "<color rgb='E68824'><b>Examen#{' rattrapage' if is_examen_rattrapage} de l'UE n°#{cour.code_ue} : #{cour.nom_ou_ue}</b></color>", inline_format: true, size: 16, align: :center
        move_down @margin_down
        text "<color rgb='E68824'><b>Le #{I18n.l cour.debut.to_date} de #{cour.debut.strftime('%Hh%M')} à #{cour.fin.strftime('%Hh%M')} en salle #{cour.salle.try(:nom)}</b></color>", inline_format: true, size: 16, align: :center

        move_down @margin_down * 2
        text "<color rgb='032E4D'><b>Vous devez :</b></color>", inline_format: true
        text "<color rgb='032E4D'><b>-    vous munir de votre carte d'étudiant</b></color>", inline_format: true
        text "<color rgb='032E4D'><b>-    vous présenter dans la salle d'examen 15 minutes avant le début de l'épreuve et attendre devant la salle que le(s) surveillant(s) soi(en)t présents. L’accès à la salle d’examen n’est autorisé qu’en présence de(s) surveillant(s)</b></color>", inline_format: true

        move_down @margin_down * 2
        consignes(papier, calculatrice, ordi_tablette, téléphone, dictionnaire)

        move_down @margin_down * 3

        if commentaires
            text "<color rgb='032E4D'><b>COMMENTAIRES</b></color>", inline_format: true
            move_down @margin_down
            text "<color rgb='032E4D'>#{commentaires}</color>", inline_format: true
        end

        move_down @margin_down * 2

        text "<color rgb='032E4D'><b>À votre arrivée dans la salle d'examen, il vous sera demandé :</b></color>", inline_format: true
        unless téléphone
            text "<color rgb='032E4D'>- d'éteindre vos téléphones portables,</color>", inline_format: true
            text "<color rgb='032E4D'>- de déposer vos sacs contenant tous les objets connectés (téléphones, montres, lunettes, oreillettes, ...) à l'entrée de la salle,</color>", inline_format: true
        end
        text "<color rgb='032E4D'>- de disposer sur votre table uniquement le matériel qui est autorisé (stylos, correcteurs, marqueurs, etc ...) en fonction des consignes indiquées par les responsables d'UE,</color>", inline_format: true
        text "<color rgb='032E4D'>- de vous installer un par table lorsque la capacité d'accueil de la salle le permet. Les surveillants sont habilités à vous demander de vous déplacer s'ils le jugent nécessaire.</color>", inline_format: true
        text "<color rgb='032E4D'>- Les copies, brouillons, sujets ne seront distribués qu'une fois que ces consignes auront été respectées et appliquées.</color>", inline_format: true

        move_down @margin_down * 2
        text "<color rgb='032E4D'><b>En cas de fraude</b>, et après la tenue d’une commission de discipline, <b>les sanctions administratives</b> encourues par les fraudeurs sont les suivantes : </color>", inline_format: true
        text "<color rgb='032E4D'>- le blâme,</color>", inline_format: true
        text "<color rgb='032E4D'>- la privation de toute mention portée sur le diplôme délivré au candidat admis,</color>", inline_format: true
        text "<color rgb='032E4D'>- l’interdiction de passer tout examen conduisant à l’obtention du baccalauréat pour une durée maximum de 5 ans ou d’un titre ou diplôme délivré par un établissement public dispensant des formations post-baccalauréat pour une durée maximum de 5 ans. Cette sanction peut être prononcée avec sursis si l’interdiction n’excède pas deux ans,</color>", inline_format: true
        text "<color rgb='032E4D'>- l’interdiction de prendre toute inscription dans un établissement public dispensant des formations post-baccalauréat pour une durée maximum de 5 ans.</color>", inline_format: true

    end

    def thesis_defense_notice(course, student)
        font "OpenSans"
        font_size 11

        image "#{@image_path}/logo_iae_2.png", :height => 60, :position => :center
        move_down @margin_down * 2
        text "<color rgb='003255'><b>#{course.formation.nom.upcase}</b></color>", inline_format: true, size: 13, align: :center
        move_down @margin_down
        text "<color rgb='E97B18'><b>Convocation Soutenance de mémoire</b></color>", inline_format: true, size: 22, align: :center

        move_down @margin_down
        table([ ["<color rgb='003255'><b>Nom : #{student.nom}</b></color>", "<color rgb='003255'><b>Prénom : #{student.prénom}</b></color>"] ],
            cell_style: { borders: [], inline_format: true, width: bounds.width / 2, size: 13, align: :center })

        move_down @margin_down * 3
        text "<color rgb='E97B18'><b>Le #{I18n.l course.debut.to_date} de #{course.debut.strftime('%Hh%M')} à #{course.fin.strftime('%Hh%M')}#{" en salle #{course.salle.nom}" if course.salle}</b></color>", inline_format: true, size: 14, align: :center

        move_down @margin_down * 2
        text "<color rgb='003255'>Les téléphones portables et tous les objets connectés (téléphones, montres, lunettes, oreillettes, ...) doivent être éteints tout au long de votre soutenance.</color>", inline_format: true, align: :justify

        move_down @margin_down * 2
        text "<color rgb='003255'><b>En cas de fraude,</b> et après la tenue d’une commission de discipline, <b>les sanctions administratives</b> encourues par les fraudeurs sont les suivantes :</color>", inline_format: true, align: :justify
        text "<color rgb='003255'>- le blâme,</color>", inline_format: true, align: :justify
        text "<color rgb='003255'>- la privation de toute mention portée sur le diplôme délivré au candidat admis,</color>", inline_format: true, align: :justify
        text "<color rgb='003255'>- l’interdiction de passer tout examen ou diplôme délivré par un établissement public dispensant des formations post-baccalauréat pour une durée maximum de 5 ans. Cette sanction peut être prononcée avec sursis si l’interdiction n’excède pas deux ans,</color>", inline_format: true, align: :justify
        text "<color rgb='003255'>- l’interdiction de prendre toute inscription dans un établissement public dispensant des formations post-baccalauréat pour une durée maximum de 5 ans.</color>", inline_format: true, align: :justify
    end

    def generate_feuille_emargement_signée(cours, étudiants_ids, étudiants_en_rattrapage_ids)

        cours.each_with_index do |cour, index|
            font_size 14

            y_position = cursor
            bounding_box([0, y_position], :width => 270) do
                image "#{@image_path}/logo@100.png", :width => 200
            end
            bounding_box([270, y_position], :width => 270) do
                move_down @margin_down
                text cour.formation.nom, style: :bold, align: :right
            end

            move_down @margin_down * 4
            text "ÉMARGEMENT PRÉSENCE", size: 16, style: :bold, align: :center
            move_down @margin_down

            font_size 12

            move_down @margin_down
            y_position = cursor
            bounding_box([0, y_position], :width => 250, :height => 100) do
                text "Date : #{I18n.l(cour.debut.to_date)}", style: :bold
            end
            bounding_box([250, y_position], :width => 250, :height => 100) do
                
                text "Horaire : #{I18n.l(cour.debut, format: :heures_min)} - #{I18n.l(cour.fin, format: :heures_min)}", style: :bold

            end
            move_down @margin_down
            text "Enseignant : #{cour.intervenant.nom_prenom}", style: :bold
            move_down @margin_down
            text "UE : #{cour.code_ue} - #{cour.nom_ou_ue}", style: :bold
            move_down @margin_down
            text "Signature :", style: :bold
            move_down @margin_down

            stroke_horizontal_rule

            font_size 14

            examen_étudiants_ids = cour.formation.etudiants.where(id: étudiants_ids).order(:nom, :prénom).pluck(:id)

            
            
            affichage_etudiants_emargement(cour, examen_étudiants_ids)
            if étudiants_en_rattrapage_ids
                affichage_etudiants_emargement(cour, étudiants_en_rattrapage_ids, true)
            end

            start_new_page unless index == cours.size - 1
        end
    end

    def affichage_etudiants_emargement(cour, étudiants_ids, autres_étudiants = false)
        if autres_étudiants
            start_new_page

            text "AUTRES ÉTUDIANTS", size: 16, style: :bold, align: :center
            move_down @margin_down
        end
        (0..étudiants_ids.length - 1).step(2).each do |index|
            # Multiple de deux parce qu'il y a un step(2)
            start_new_page if (index%10 == 6)
            move_down @margin_down

            etudiant = Etudiant.find(étudiants_ids[index])
            presence = Presence.find_by(cour_id: cour.id, etudiant_id: etudiant.id)

            if index < étudiants_ids.length - 1
                next_etudiant = Etudiant.find(étudiants_ids[index + 1])
                presence_next_etudiant = Presence.find_by(cour_id: cour.id, etudiant_id: next_etudiant.id)
            end

            y_position = cursor
            bounding_box([0, y_position], :width => 270) do
                text "<b>#{etudiant.nom.upcase}</b> #{etudiant.prénom.humanize}", inline_format: true
                text "#{etudiant.formation.nom}", inline_format: true
                if presence
                    if presence.signature
                        svg Base64.decode64(presence.signature.split(',')[1]), height: 50
                    else
                        move_down @margin_down * 3.4
                    end
                    move_down @margin_down
                    text presence.workflow_state.humanize
                else
                    move_down @margin_down * 6
                end
            end

            if next_etudiant
                bounding_box([270, y_position], :width => 270) do
                    text "<b>#{next_etudiant.nom.upcase}</b> #{next_etudiant.prénom.humanize}", inline_format: true
                    text "#{next_etudiant.formation.nom}", inline_format: true
                    if presence_next_etudiant
                        if presence_next_etudiant.signature
                            svg Base64.decode64(presence_next_etudiant.signature.split(',')[1]), height: 50
                        else
                            move_down @margin_down * 3.4
                        end
                        move_down @margin_down
                        text presence_next_etudiant.workflow_state.humanize
                    else
                        move_down @margin_down * 6
                    end
                end
            end

            move_down @margin_down
            stroke_horizontal_rule

        end
    end

    def consignes(papier, calculatrice, ordi_tablette, téléphone, dictionnaire)
        text "<color rgb='032E4D'><b>CONSIGNES :</b></color>", inline_format: true

        if papier || calculatrice || ordi_tablette || téléphone || dictionnaire
            move_down @margin_down 
            text "<color rgb='032E4D'><i>Sont autorisés :</i></color>", inline_format: true

            if papier
                text "<color rgb='032E4D'> - Documents papier</color>", inline_format: true, style: :bold
            end
            if calculatrice
                text "<color rgb='032E4D'> - Calculatrice de poche à fonctionnement autonome, sans imprimante et sans aucun moyen de transmission</color>", inline_format: true, style: :bold
            end
            if ordi_tablette
                text "<color rgb='032E4D'> - Les ordinateurs et tablettes</color>", inline_format: true, style: :bold
            end
            if téléphone
                text "<color rgb='032E4D'> - Les téléphones portables</color>", inline_format: true, style: :bold
            end
            if dictionnaire
                text "<color rgb='032E4D'> - Les dictionnaires</color>", inline_format: true, style: :bold
            end
        end
        move_down @margin_down

        text "<color rgb='032E4D'><i>Sont interdits :</i></color>", inline_format: true

        if !papier
            text "<color rgb='032E4D'> - Documents papier</color>", inline_format: true, style: :bold
        end
        if !calculatrice
            text "<color rgb='032E4D'> - Calculatrice de poche à fonctionnement autonome, sans imprimante et sans aucun moyen de transmission</color>", inline_format: true, style: :bold
        end
        if !ordi_tablette
            text "<color rgb='032E4D'> - Les ordinateurs et tablettes</color>", inline_format: true, style: :bold
        end
        if !téléphone
            text "<color rgb='032E4D'> - Les téléphones portables</color>", inline_format: true, style: :bold
        end
        if !dictionnaire
            text "<color rgb='032E4D'> - Les dictionnaires</color>", inline_format: true, style: :bold
        end
    end

end
