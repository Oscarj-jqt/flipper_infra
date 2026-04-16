# CLAUDE.md — Flipper Infra

## WHY
Ce repo centralise toute l'infrastructure du projet Flipper (HETIC final project).
Il provisionne l'environnement d'exécution pour tous les services (back, front) via Terraform + Kubernetes + ArgoCD.

---

## WHAT

Repo d'infrastructure as Code (IaC) pour le projet Flipper, organisé en 3 couches :
- **Terraform** — provisionne le cluster Kubernetes (Kind en local, cloud en prod)
- **Kubernetes** — décrit l'état désiré des services (manifests YAML)
- **ArgoCD** — synchronise automatiquement le cluster avec ce repo (GitOps)

**Structure des dossiers :**
```
terraform/          → Provisioning du cluster K8s (Kind local)
  ├── versions.tf   → Versions Terraform + providers
  ├── variables.tf  → Paramètres configurables
  ├── outputs.tf    → Valeurs exportées (IP, kubeconfig...)
  ├── main.tf       → Ressources principales
  └── modules/      → Modules réutilisables (gke/, network/, kind/)
k8s/                → Manifests Kubernetes
  ├── namespace.yaml
  ├── deployment.yaml
  ├── service.yaml
  ├── ingress.yaml
  ├── configmap.yaml
  └── secret.yaml
argocd/             → Configuration ArgoCD (GitOps)
  └── application.yaml
.github/workflows/  → CI (terraform validate/plan) + update-center
```

**Ce repo est un submodule de `fouuuadi/Flipper_Center`.**
Tout merge sur `main` déclenche une mise à jour automatique du submodule via `update-center.yml`.

---

## HOW

**Provider local :** Kind (Kubernetes in Docker) — pas de cloud requis en dev

**Commandes de base :**
```bash
terraform init      # Initialise les providers
terraform fmt       # Formate les fichiers .tf
terraform validate  # Valide la syntaxe
terraform plan      # Preview des changements
terraform apply     # Applique l'infra
terraform destroy   # Détruit l'infra (dangereux)
```

**Commits :** Conventional Commits obligatoires
- `feat(terraform):`, `feat(k8s):`, `feat(argocd):`
- `fix(terraform):`, `chore:`, `ci:`

**Variables d'environnement :** jamais de credentials en clair dans les `.tf` — utiliser `variables.tf` + `terraform.tfvars` (non commité)

---

## RÈGLES

- **NE JAMAIS** committer `terraform.tfstate` ni `terraform.tfvars` (secrets)
- **NE JAMAIS** faire `terraform apply` sans avoir fait `terraform plan` avant
- **NE JAMAIS** faire `terraform destroy` sans confirmation explicite de l'humain
- **NE JAMAIS** stocker de credentials, tokens ou passwords dans les fichiers `.tf`
- **NE JAMAIS** pusher directement sur `main` — passer par une PR
- **NE PAS** modifier manuellement le `terraform.tfstate`

---

## ARCHITECTURE

**Décisions majeures :**

1. **Kind comme provider local** — simule un vrai cluster K8s sur Mac sans cloud
2. **GitOps via ArgoCD** — le repo est la source de vérité, ArgoCD applique automatiquement
3. **Séparation terraform / k8s / argocd** — chaque couche a son dossier dédié
4. **State Terraform local** en dev — à migrer vers un backend remote (GCS/S3) en prod
5. **Ce repo est infra-only** — ne contient jamais de code applicatif (Python, JS, etc.)

**Flux complet :**
```
terraform apply       → cluster K8s créé (Kind local)
kubectl apply k8s/    → services déployés
ArgoCD                → synchronise automatiquement sur chaque commit
```

**Images Docker sources :**
- Backend : `ghcr.io/fouuuadi/flipper-backend:latest`
- Frontend : à définir
