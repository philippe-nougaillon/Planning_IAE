import { Controller } from "@hotwired/stimulus"
import Rails from "@rails/ujs";

// Connects to data-controller="checkbox-select-for-examen"
export default class extends Controller {

  static targets = ["intervenant_id", "hss", "no_send_to_edusign", "notify_exam_service"]

  select_checkboxes(){
    Rails.ajax({
      type: "GET",
      url:  "/intervenants/is_specific_intervenant.json",
      data: "intervenant_id=" + this.intervenant_idTarget.value,
      success: (data) => {
        this.notify_exam_serviceTarget.classList.toggle("hidden", !data["examen"])
        if(data["examen"]){
          this.hssTarget.checked = true
          this.no_send_to_edusignTarget.checked = true
        }else if(data["a_confirmer"]) {
          this.no_send_to_edusignTarget.checked = true
        } else {
          this.hssTarget.checked = false
          this.no_send_to_edusignTarget.checked = false
        }
      }
    })
  }
}
