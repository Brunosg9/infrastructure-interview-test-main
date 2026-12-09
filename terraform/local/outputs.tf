output "kube_context" {
  description = "kubectl context of the cluster."
  value       = local.kubecontext
}

output "gateway_address_command" {
  description = "Command printing the public address of the API."
  value       = "kubectl --context ${local.kubecontext} -n envoy-gateway-system get gateway public -o jsonpath='{.status.addresses[0].value}'"
}
