output "engine_vm_public_ip" {
  description = "Public IP of the engine/API gateway VM"
  value       = google_compute_instance.engine_vm.network_interface[0].access_config[0].nat_ip
}

output "engine_vm_internal_ip" {
  value = google_compute_instance.engine_vm.network_interface[0].network_ip
}

output "inference_vm_internal_ip" {
  value = google_compute_instance.inference_vm.network_interface[0].network_ip
}