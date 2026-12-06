# Publier sur pub.dev

Procédure de publication des paquets `tn_payments_core` et `tn_payments`.
Seul le mainteneur publie, depuis son poste, après relecture.

> ⚠️ **Une version publiée ne peut pas être supprimée de pub.dev.** On peut
> seulement la marquer *retracted* (7 jours après la publication au plus) ou
> marquer le paquet *discontinued*. Relisez tout avant de répondre `y`.

## Ordre

1. **`tn_payments_core`** d'abord : `tn_payments` en dépend (`^0.1.0`).
2. **`tn_payments`** ensuite, une fois le core visible sur pub.dev.

`mock_gateway` et `example/` ne sont **pas** publiés (`publish_to: none`).

Dans ce dépôt (workspace pub), `flutter pub publish --dry-run` réussit pour
`tn_payments` même si le core n'est pas encore sur pub.dev, car le core est
résolu depuis le dossier voisin. Le vrai `publish` doit quand même attendre
que le core existe sur pub.dev.

## Avant de publier

- [ ] `main` est à jour et la CI est verte (`gh run list --limit 1`).
- [ ] `version:` est identique dans les deux `pubspec.yaml`, et
      `tn_payments` dépend de `tn_payments_core: ^<même version>`.
- [ ] Chaque `CHANGELOG.md` de paquet commence par `## <version>`.
- [ ] Le dépôt est propre : `git status` ne montre rien.
- [ ] Les dry runs ne donnent **0 warning** et la liste des fichiers ne
      contient ni `.env`, ni clé, ni `build/`.

## Commandes (version 0.1.0)

Depuis la racine du dépôt :

```bash
git switch main
git pull
git status                      # doit être propre
gh run list --limit 1           # dernier run : completed / success

# Vérifications finales
dart format --output=none --set-exit-if-changed .
flutter analyze --no-fatal-infos
./tool/test_all.sh

# Connexion à pub.dev (ouvre le navigateur, compte Google) — une seule fois
dart pub login

# 1) Le core
cd packages/tn_payments_core
dart pub publish --dry-run      # relire la liste des fichiers
dart pub publish                # répondre y
cd ../..
# Attendre que https://pub.dev/packages/tn_payments_core affiche 0.1.0

# 2) Le paquet Flutter
cd packages/tn_payments
flutter pub publish --dry-run
flutter pub publish             # répondre y
cd ../..

# 3) Tag de la version publiée
git tag -a v0.1.0 -m "tn_payments 0.1.0 / tn_payments_core 0.1.0"
git push origin v0.1.0
```

Le tag se crée **après** la publication des deux paquets, sur le commit
publié.

## Après la publication

- README racine : remplacer « Bientôt disponible sur pub.dev » par les liens
  pub.dev, et ajouter les badges de version :
  `https://img.shields.io/pub/v/tn_payments_core` et
  `https://img.shields.io/pub/v/tn_payments`.
- Créer une release GitHub depuis le tag :
  `gh release create v0.1.0 --title "v0.1.0" --notes-file CHANGELOG.md`.
- Vérifier le score pub.dev (onglet *Scores*) quelques heures plus tard.

## Versions suivantes

- Correctif : `0.1.1` ; nouvelle fonctionnalité : `0.2.0` (avant 1.0.0, un
  changement incompatible passe aussi en `0.x+1.0`).
- Monter la version dans le(s) `pubspec.yaml` concerné(s), ajouter l'entrée en
  tête du `CHANGELOG.md`, et si le core change d'API, la contrainte
  `tn_payments_core` dans `packages/tn_payments/pubspec.yaml`.
- Même ordre : le core d'abord, puis `tn_payments` ; tag `vX.Y.Z` ensuite.
