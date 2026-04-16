# 03 — Kustomize : gérer plusieurs environnements

## Pourquoi Kustomize ?

**Le problème :** On voulait pouvoir lancer l'infra en dev (avec des images buildées localement) ET en prod (avec les images publiées sur GHCR depuis main). Mais on ne voulait pas dupliquer tous les manifests YAML.

**La solution :** Kustomize permet de définir une base commune et d'appliquer des "patches" par environnement. C'est natif Kubernetes (intégré dans `kubectl`), pas besoin d'installer quoi que ce soit.

---

## Structure mise en place

```
k8s/
  base/                        → manifests communs (ne changent pas)
    namespace.yaml
    configmap.yaml
    deployment.yaml
    service.yaml
    gateway.yaml
    httproute.yaml
    secret.yaml.example
    kustomization.yaml         → liste des fichiers de la base
  overlays/
    dev/
      kustomization.yaml       → patch : images locales + imagePullPolicy: Never
    prod/
      kustomization.yaml       → patch : images GHCR latest
```

---

## Ce qu'on a galéré à comprendre

### 1. imagePullPolicy: Never

En dev, on charge les images dans Kind avec `kind load docker-image`. Si on oublie de mettre `imagePullPolicy: Never`, Kubernetes va quand même essayer de télécharger l'image sur internet — et échouer parce qu'elle n'existe pas sur GHCR avec le tag `dev`.

**Règle :** image locale dans Kind → toujours `imagePullPolicy: Never`

### 2. La base ne contient pas les images finales

Dans `base/deployment.yaml`, les images sont définies avec leurs noms GHCR. Les overlays utilisent la directive `images:` pour les remplacer. Kustomize fait le remplacement au moment du `kubectl apply`, pas dans les fichiers.

### 3. Kustomize ne gère pas les secrets

On ne met pas `secret.yaml` dans la base (il n'est pas commité). Chaque dev crée son `k8s/base/secret.yaml` localement à partir de `secret.yaml.example`.

---

## Commandes

### Lancer en dev (images locales)

```bash
# 1. Builder l'image localement (dans le repo backend)
docker build -t flipper-backend:dev .

# 2. Charger dans Kind
kind load docker-image flipper-backend:dev --name flipper-local

# 3. Appliquer le secret (une seule fois)
kubectl apply -f k8s/base/secret.yaml -n flipper

# 4. Appliquer l'overlay dev
kubectl apply -k k8s/overlays/dev
```

### Lancer en prod (images GHCR)

```bash
kubectl apply -k k8s/overlays/prod
```

### Voir ce que Kustomize va générer (sans appliquer)

```bash
kubectl kustomize k8s/overlays/dev
kubectl kustomize k8s/overlays/prod
```

---

## Pourquoi pas Helm ?

Helm est plus puissant mais beaucoup plus complexe (templates, values files, chart repositories...). Pour notre cas d'usage (deux environnements, quelques images à switcher), Kustomize est largement suffisant et plus simple à maintenir.
