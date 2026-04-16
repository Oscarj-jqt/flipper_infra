# Cours 01 — Terraform + Kind : créer un cluster K8s local

## C'est quoi concrètement ?

**Terraform** est un outil qui lit des fichiers `.tf` et provisionne de l'infrastructure.
Tu décris ce que tu veux (un cluster, un réseau, une base de données) et Terraform le crée, le modifie, ou le détruit.

**Kind** (Kubernetes IN Docker) simule un vrai cluster Kubernetes dans des containers Docker sur ton Mac.
Résultat : tu as un cluster K8s fonctionnel sans payer de cloud.

---

## L'architecture locale

```
ton Mac
  └── Docker
        ├── container "flipper-local-control-plane"   → le cerveau du cluster
        └── container "flipper-local-worker"          → là où tes apps tournent
```

C'est exactement le même comportement qu'un cluster GKE (Google) ou EKS (AWS), juste local.

---

## Les fichiers créés

### `versions.tf` — les dépendances
Déclare quelle version de Terraform et quels providers (plugins) sont nécessaires.
Le provider `tehcyx/kind` est le plugin qui sait parler à Kind.

Terraform tout seul ne sait rien faire — il a besoin de providers pour interagir avec des systèmes externes.

Terraform core
    └── provider "tehcyx/kind"   → sait créer/détruire des clusters Kind
    └── provider "hashicorp/aws" → sait créer des ressources AWS
    └── provider "hashicorp/google" → sait créer des ressources GCP


```hcl
terraform {
  required_version = ">= 1.5.0"
  required_providers {
    kind = {
      source  = "tehcyx/kind"
      version = "~> 0.4.0"
    }
  }
}
```

### `variables.tf` — les paramètres configurables
Permet de changer le nom du cluster ou la version K8s sans toucher au code.

```hcl
variable "cluster_name" {
  default = "flipper-local"
}
variable "k8s_version" {
  default = "v1.31.0"
}
```

### `main.tf` — la ressource principale
Décrit le cluster : 1 nœud control-plane + 1 nœud worker.
- **control-plane** : gère le cluster (scheduling, état désiré)
- **worker** : exécute les containers de tes apps

### `outputs.tf` — les valeurs exportées
Expose le nom du cluster et le kubeconfig (le fichier de connexion au cluster).
`sensitive = true` sur le kubeconfig → Terraform ne l'affiche pas en clair dans les logs.

---

## Les commandes à retenir

```bash
# Depuis le dossier terraform/
terraform init      # télécharge le provider tehcyx/kind
terraform fmt       # formate les fichiers .tf (style)
terraform validate  # vérifie la syntaxe sans rien créer
terraform plan      # preview : "voilà ce que je vais créer"
terraform apply     # crée réellement le cluster dans Docker
terraform destroy   # supprime le cluster (dangereux, toujours confirmer)
```

**Règle absolue :** toujours `plan` avant `apply`.

---

## Ce que ça crée dans Docker

Après `terraform apply`, tu peux voir les containers Kind avec :
```bash
docker ps
```
Tu verras deux containers : `flipper-local-control-plane` et `flipper-local-worker`.

Et vérifier le cluster avec :
```bash
kubectl get nodes
```

---

## Ce qui ne doit JAMAIS être commité (.gitignore)

| Fichier | Dans .gitignore ? | Pourquoi |
|---|---|---|
| `.terraform/` | ✅ ignoré | Dossier créé par `terraform init`, contient les providers téléchargés (binaires lourds). Chaque dev le régénère avec `terraform init`, inutile de le versionner. |
| `*.tfstate` | ✅ ignoré | Fichier d'état de Terraform — il garde la mémoire de ce qui existe réellement dans ton infra. Peut contenir des secrets en clair (passwords, IPs, tokens). Ne jamais commiter, jamais modifier à la main. |
| `terraform.tfvars` | ✅ ignoré | Fichier où tu mets tes vraies valeurs de variables (ex: tokens, noms de projet perso). C'est le fichier "secrets" de Terraform. Chaque dev a le sien en local. |
| `.terraform.lock.hcl` | ❌ commité | C'est l'équivalent du `package-lock.json`. Il fixe les versions exactes des providers utilisés. Tout le monde dans l'équipe utilise exactement le même provider. **Doit être commité.** |

---

## Prochaine étape
→ **Cours 02 — Kubernetes : déployer le back et le front dans le cluster**
