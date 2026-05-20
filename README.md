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

> Le script installe automatiquement tous les outils manquants (Docker, Terraform, kubectl, Kind).
> Plateformes supportées : **macOS**, **Linux** (Ubuntu/Debian, Fedora, Arch), **Windows WSL2**

```bash
# Cloner le repo
git clone https://github.com/fouuuadi/Flipper_infra.git
cd Flipper_infra

# Lancer en dev (images locales)
./scripts/setup.sh dev

# Lancer en prod (images GHCR depuis main)
./scripts/setup.sh prod
```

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
  setup.sh          → Script de démarrage automatique
argocd/             → Configuration ArgoCD (GitOps)
.github/workflows/  → CI + update submodule
docs/cours/         → Notes d'apprentissage
```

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
