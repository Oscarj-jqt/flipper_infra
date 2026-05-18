# CLAUDE.md — Flipper Infra

## WHY

Infrastructure as Code du projet **Flipper** (HETIC Web3, projet final).

Le projet Flipper consiste à recréer un flipper virtuel composé de **3 applications
front temps réel** (Playfield 3D, Backglass, DMD) + **backend FastAPI** + **broker MQTT**
(pour piloter les IoT : solénoïdes + contrôleurs) + IA, le tout démontré sur un flipper
physique mis à disposition par HETIC.

**Ce repo provisionne l'environnement d'exécution** (cluster K8s local) qui héberge
toutes ces applications. Il ne contient **aucun code applicatif** (Three.js, Node, IA…)
— uniquement de l'infra.

**Critères d'évaluation** (note /100 + bonus jusqu'à +20) :
- Code & Architecture : **10 pts** → propreté, modularité IaC
- Documentation : **10 pts** → README, schémas, choix techniques justifiés
- Présentation orale : **10 pts** → démo live sur le flipper physique HETIC
- IoT / Contrôleurs : **5 pts** → solénoïdes + clavier simulé
- Fonctionnalités de base : **80 pts** → couvertes par les repos applicatifs

---

## WHAT

**Stack technique** :

| Couche | Outil | Rôle |
|---|---|---|
| Cluster | Terraform + Kind | Cluster Kubernetes local (Docker-in-Docker) |
| Services | Kubernetes + Kustomize | Manifests des apps (base + overlays) |
| Routing | Gateway API + Nginx | Expose les services sur `flipper.local` |
| GitOps | ArgoCD | Synchronise le cluster avec ce repo |
| CI | GitHub Actions | Validate Terraform + update submodule |

**Structure des dossiers** :

```
terraform/        → provisioning du cluster Kind
  versions.tf     → versions Terraform + providers
  variables.tf    → paramètres configurables
  main.tf         → ressources principales (cluster Kind)
  outputs.tf      → kubeconfig, IP exposées…
k8s/
  base/           → manifests communs (namespace, deployments, services, gateway, httproute)
  overlays/
    dev/          → patch images locales (imagePullPolicy: Never)
    prod/         → patch images GHCR latest
scripts/
  setup.sh        → démarrage automatique (installe outils manquants si besoin)
argocd/           → configuration ArgoCD (Application CRD)
docs/cours/       → notes d'apprentissage (Terraform, K8s, Kustomize…)
.github/
  workflows/      → CI Terraform + update-center (sync submodule vers Flipper_Center)
  ISSUE_TEMPLATE/ → templates issues (bug, feature, chore, refactor)
```

Ce repo est un **submodule de `fouuuadi/Flipper_Center`** (repo agrégateur du projet).
Chaque merge sur `main` met à jour le submodule via le workflow `update-center.yml`.

**Images Docker sources** :
- Backend : `ghcr.io/fouuuadi/flipper-backend:latest`
- Frontend / Playfield / Backglass / DMD : à définir au fur et à mesure

---

## HOW

**Démarrage complet (depuis zéro)** :

```bash
./scripts/setup.sh dev    # images buildées localement
./scripts/setup.sh prod   # images GHCR latest
```

Puis ouvrir [http://flipper.local](http://flipper.local).

**Workflow Terraform** :

```bash
terraform -chdir=terraform init       # init providers
terraform -chdir=terraform fmt        # formate les .tf
terraform -chdir=terraform validate   # valide la syntaxe
terraform -chdir=terraform plan       # preview des changements
terraform -chdir=terraform apply      # applique l'infra
terraform -chdir=terraform destroy    # détruit l'infra (DANGER)
```

**Charger une image locale en dev** :

```bash
docker build -t flipper-backend:dev .
kind load docker-image flipper-backend:dev --name flipper-local
kubectl rollout restart deployment/backend -n flipper
```

**Inspecter le cluster** :

```bash
kubectl get pods -n flipper
kubectl logs -n flipper <pod>
kubectl describe -n flipper <resource>
```

---

## RÈGLES

**Contraintes du sujet** :
- Tout doit tourner **en local** (pas de cloud payant, contrainte du projet)
- Démo finale sur le **flipper physique HETIC** : 3 machines + 10 solénoïdes + clavier IoT
- Livrable doc obligatoire : README + schéma d'archi + justification des choix techniques

**Sécurité (critique)** :
- **NE JAMAIS** committer `terraform.tfstate` ni `terraform.tfvars` (secrets)
- **NE JAMAIS** stocker de credentials/tokens/passwords en clair dans les `.tf` ou les manifests K8s
- Utiliser `Secret` K8s + `secret.yaml.example` comme template (pattern déjà en place dans `k8s/base/`)
- **NE PAS** modifier manuellement `terraform.tfstate`

**Workflow Terraform** :
- **NE JAMAIS** faire `terraform apply` sans `plan` avant
- **NE JAMAIS** faire `terraform destroy` sans confirmation humaine explicite
- Toujours `terraform fmt` avant commit

**Workflow Git (groupe)** :
- Travail par **branches** + **PRs** vers `main` (jamais de push direct sur `main`)
- Tâches réparties via **issues GitHub** (templates dans `.github/ISSUE_TEMPLATE/`)
- PRs utilisent le template `.github/PULL_REQUEST_TEMPLATE.md`
- Review d'au moins un membre du groupe avant merge (recommandé)

---

## CONVENTIONS

**Commits** — Conventional Commits en anglais :
- Types : `feat`, `fix`, `refactor`, `docs`, `chore`, `test`, `ci`
- Scopes : `terraform`, `k8s`, `argocd`, `scripts`, `ci`, `docs`
- Exemples : `feat(k8s): add httproute for backend`, `fix(terraform): bump kind provider`
- 1 commit = 1 intention claire

**Branches** :
- `feat/<sujet-court>`, `fix/<sujet-court>`, `chore/<sujet-court>`, `docs/<sujet-court>`

**Langues** :
- Commentaires dans le code (`.tf`, `.yaml`) : **anglais**, sobres, seulement si non-évident
- Documentation (README, `docs/cours/`) : **français**
- Messages de commit : **anglais**

**Style** :
- `.tf` : formatés via `terraform fmt` (obligatoire avant commit)
- YAML K8s : 2 espaces d'indentation, pas de tabs
- Pas de TODO non-suivis dans le code mergé (créer une issue à la place)
- Pas de fichiers commentés / morts dans le repo

---

## ARCHITECTURE

**Décisions majeures** :

1. **Kind comme provider local** — simule un vrai cluster K8s sur Mac/Linux sans cloud
2. **GitOps via ArgoCD** — le repo est la source de vérité, ArgoCD applique automatiquement
3. **Séparation `terraform/` / `k8s/` / `argocd/`** — chaque couche a son dossier dédié
4. **Kustomize overlays `dev/` et `prod/`** — même base, configs différentes selon l'env
5. **State Terraform local** en dev — à migrer vers un backend remote (GCS/S3) si besoin en prod
6. **Repo infra-only** — jamais de code applicatif (Python, JS, etc.)

**Flux complet** :
```
terraform apply           → cluster K8s Kind créé
kubectl apply -k k8s/...  → services déployés (via Kustomize)
ArgoCD                    → synchronise automatiquement à chaque push sur main
```
