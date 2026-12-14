import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="option-fields"
// Bascule l'affichage entre le champ "description" (texte libre) et le champ
// "intervenant" (select) selon la catégorie d'option choisie.
// La catégorie "surveillance_2" affiche le select d'intervenant ; les autres
// catégories affichent le textarea de description.
export default class extends Controller {
  static targets = ["categorie", "descriptionField", "intervenantField", "description", "intervenant", "studentsField", "students", "securityAlert", "userField", "user"]

  connect() {
    this.toggle()
  }

  toggle() {
    const isSurveillance2 = this.categorieTarget.value === "surveillance_2"
    const isEvent = this.categorieTarget.value === "event"
    const isLogistics = isEvent || this.categorieTarget.value === "commande"

    this.descriptionFieldTarget.classList.toggle("hidden", isSurveillance2)
    this.intervenantFieldTarget.classList.toggle("hidden", !isSurveillance2)
    this.studentsFieldTarget.classList.toggle("hidden", !isEvent)
    this.userFieldTarget.classList.toggle("hidden", !isLogistics)

    // On évite de bloquer la soumission via un champ "required" caché.
    if (this.hasDescriptionTarget) {
      this.descriptionTarget.required = !isSurveillance2
      this.descriptionTarget.disabled = isSurveillance2
    }
    if (this.hasIntervenantTarget) {
      this.intervenantTarget.required = isSurveillance2
      this.intervenantTarget.disabled = !isSurveillance2
    }
    if (this.hasStudentsTarget) {
      this.studentsTarget.required = isEvent
      this.studentsTarget.disabled = !isEvent
    }
    // Masqué, le select "Demandeur" n'est pas envoyé : le champ caché user_id,
    // placé avant lui, garde alors le demandeur d'origine.
    if (this.hasUserTarget) {
      this.userTarget.disabled = !isLogistics
    }
    this.checkStudents()
  }

  checkStudents() {
    const salle = document.getElementById("cour_salle_id")?.selectedOptions[0]
    this.securityAlertTarget.classList.toggle("hidden", !salle?.dataset.places || salle.dataset.bloc == "Z" || this.studentsTarget.value <= parseInt(salle.dataset.places))
  }
}
