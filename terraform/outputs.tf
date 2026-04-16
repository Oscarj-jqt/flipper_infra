output "cluster_name" {
  description = "Nom du cluster Kind créé"
  value       = kind_cluster.flipper.name
}

output "kubeconfig" {
  description = "Contenu du kubeconfig pour se connecter au cluster"
  value       = kind_cluster.flipper.kubeconfig
  sensitive   = true
}
