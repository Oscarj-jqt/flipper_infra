# Flipper Infra

Infrastructure as Code du projet Flipper (HETIC final project).
Provisionne et déploie tous les services via Terraform + Kubernetes + ArgoCD.

---

## Stack

| Couche | Outil | Rôle |
|---|---|---|
| Cluster | Terraform + Kind | Crée le cluster K8s en local |
| Services | Kubernetes + Kustomize | Déploie backend, frontend, MySQL |
| Routing | Gateway API + Nginx | Expose les services sur `flipper.local` |
| GitOps | ArgoCD | Synchronise le cluster avec ce repo |

---

## Démarrage rapide

Deux modes au choix :

### Mode 1 — **Containerisé** (recommandé, cross-platform)

Seul prérequis : **Docker** (Desktop sur Mac/Windows, ou Docker Engine sur Linux). Tout le reste (Terraform, kubectl, Kind) est embarqué dans un container outillage.

```bash
git clone https://github.com/fouuuadi/Flipper_infra.git
cd Flipper_infra

# Optionnel : indique où sont les repos back/front (sinon builds skippés)
export FLIPPER_BACKEND_PATH=~/hetic/Flipper_back
export FLIPPER_FRONTEND_PATH=~/hetic/Flipper_front

./flipper.sh up         # démarre toute la stack
./flipper.sh status     # état des pods et port-forwards
./flipper.sh down       # teardown complet
```

Plateformes : **macOS**, **Linux**, **Windows** (via Git Bash + Docker Desktop / WSL2).

### Mode 2 — **Natif** (avec installation locale des outils)

Le script `setup.sh` installe automatiquement Docker, Terraform, kubectl, Kind si manquants. Plus rapide mais nécessite d'installer la chaîne d'outillage sur ta machine.

```bash
./scripts/setup.sh dev     # images buildées localement
./scripts/setup.sh prod    # images GHCR depuis main
```

Plateformes : **macOS**, **Linux** (Ubuntu/Debian, Fedora, Arch), **Windows WSL2**

Puis ouvrir [http://localhost:8081](http://localhost:8081) (Playfield).

## Services exposés

Les **3 applications front** (Playfield, Backglass, DMD) sont destinées à tourner sur **3 machines clientes physiques distinctes** lors de la démo HETIC. En local, chacune est exposée sur son propre port pour pouvoir les ouvrir en parallèle dans 3 onglets / fenêtres.

| Service | URL | Description |
|---|---|---|
| Playfield (3D) | http://localhost:8081 | Application principale (vue de dessus, Three.js) |
| Backglass | http://localhost:8082 | Écran arrière (animations, scores) |
| DMD | http://localhost:8083 | Dot-Matrix Display (affichage rétro) |
| API backend | http://localhost:8080/api | API FastAPI |
| phpMyAdmin | http://localhost:8080/phpmyadmin/ | Interface MySQL (login `root` + password du `secret.yaml`) |

> Note : si tu accèdes à phpMyAdmin sans le `/` final, un redirect 301 t'envoie automatiquement vers la bonne URL.

---

## Environnements

| Commande | Images | Usage |
|---|---|---|
| `./scripts/setup.sh dev` | Images buildées localement via `kind load` | Développement local |
| `./scripts/setup.sh prod` | `ghcr.io/fouuuadi/flipper-*:latest` depuis GHCR | Staging / validation |

### Workflow dev (charger une image locale)

```bash
# Dans le repo backend ou frontend
docker build -t flipper-backend:dev .

# Charger dans Kind
kind load docker-image flipper-backend:dev --name flipper-local

# Redémarrer le pod pour qu'il prenne la nouvelle image
kubectl rollout restart deployment/backend -n flipper
```

### Override des chemins repos (quand Flipper_infra n'est pas dans Flipper_Center)

Par défaut, `setup.sh` cherche les repos `Flipper_back` et `Flipper_front` à côté de `Flipper_infra` (cas standard : tout dans `Flipper_Center/`). Si tu lances le script depuis un autre emplacement (ex: `~/hetic/Flipper_infra/`), tu peux forcer les chemins avec deux variables d'environnement :

```bash
FLIPPER_BACKEND_PATH=~/hetic/Flipper_back \
FLIPPER_FRONTEND_PATH=~/hetic/Flipper_front \
./scripts/setup.sh dev --yes
```

---

## Structure

```
terraform/          → Provisioning du cluster K8s (Kind local)
k8s/
  base/             → Manifests communs (namespace, deployments, services, gateway)
  overlays/
    dev/            → Patch images locales + imagePullPolicy: Never
    prod/           → Patch images GHCR latest
scripts/
  setup.sh          → Script de démarrage natif (installe les outils manquants)
docker/
  Dockerfile.setup  → Image outillage (terraform + kubectl + kind) pour mode containerisé
docker-compose.yml  → Orchestration du container outillage (volumes + ports)
flipper.sh          → Wrapper user-facing pour le mode containerisé (up/down/status)
argocd/             → Configuration ArgoCD (GitOps)
.github/workflows/  → CI + update submodule
docs/cours/         → Notes d'apprentissage
```

## Mode containerisé — comment ça marche ?

Le pattern utilisé est **Docker-out-of-Docker (DooD)** :

```
┌─ Host (Mac/Linux/Win) ─────────────────────────────────────────┐
│                                                                │
│   ./flipper.sh up                                              │
│        │                                                       │
│        ▼                                                       │
│   ┌─ Container flipper-setup ──────────────────────────┐       │
│   │  - terraform                                       │       │
│   │  - kubectl                                         │       │
│   │  - kind                                            │       │
│   │  - docker-cli (parle au socket host via volume)    │       │
│   │                                                    │       │
│   │  → kind create cluster                             │       │
│   │  → terraform apply                                 │       │
│   │  → kubectl apply -k k8s/overlays/dev               │       │
│   │  → docker build (back + 3 fronts)                  │       │
│   │  → kind load docker-image                          │       │
│   │  → kubectl port-forward --address 0.0.0.0          │       │
│   └────────────────────────────────────────────────────┘       │
│        │                       │                               │
│        │ /var/run/docker.sock  │ network: kind                 │
│        ▼                       ▼                               │
│   ┌─ Cluster Kind (containers sur le host) ────────────┐       │
│   │  flipper-local-control-plane                       │       │
│   │  flipper-local-worker                              │       │
│   └────────────────────────────────────────────────────┘       │
│                                                                │
│   Ports publiés 8080-8083 → accessibles via http://localhost   │
└────────────────────────────────────────────────────────────────┘
```

**Subtilités** :
- Le container outillage s'auto-attache au réseau Docker `kind` après création du cluster (sinon kubectl ne peut pas joindre l'API server)
- Les port-forwards bind sur `0.0.0.0` dans le container (pour être accessibles via les ports publiés)
- Le container reste vivant (`tail -f /dev/null`) pour ne pas tuer les port-forwards en background

---

## Teardown

```bash
terraform destroy
```

---

## Prérequis Windows

Sur Windows, utilise **WSL2** (Windows Subsystem for Linux) :
- [Installer WSL2](https://docs.microsoft.com/fr-fr/windows/wsl/install)
- Puis lance le script depuis un terminal WSL
