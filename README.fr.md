# VolumeDeck

[English](README.md) · [Türkçe](README.tr.md) · [简体中文](README.zh-Hans.md) · [Español](README.es.md) · [हिन्दी](README.hi.md) · [العربية](README.ar.md) · Français

Une petite app pour la barre des menus de macOS qui affiche les apps en train d’émettre du son et permet de baisser ou de couper le son de chacune séparément.

## Configuration requise

- macOS 14.2 ou version ultérieure
- Outils de ligne de commande Xcode (Swift)

## Compilation et installation

```sh
./build.sh            # compile et signe build/VolumeDeck.app
./build.sh --install  # l’installe aussi dans ~/Applications et l’ouvre
```

L’identité de signature est la première identité « Apple Development » du trousseau, ou celle indiquée dans `VOLUMEDECK_SIGN_ID`. Si aucune n’est trouvée, une signature ad hoc est utilisée et les autorisations peuvent être réinitialisées à chaque compilation.

Pour utiliser un autre bundle ID, définissez `VOLUMEDECK_BUNDLE_ID` (par défaut `app.volumedeck.VolumeDeck`).

## Autorisation

À la première utilisation, macOS demande l’autorisation « Enregistrement des sons du système ». Sans elle, aucune app ne peut être ajustée. Si une app ajustée n’émet plus de son, autorisez VolumeDeck dans Réglages Système > Confidentialité et sécurité > Enregistrement de l’écran et des sons du système.

## Utilisation

- **En lecture** : apps qui émettent du son en ce moment. **Récents** : apps qui se sont arrêtées au cours des 10 dernières minutes. **Ajustées** : autres apps dont le réglage a été modifié.
- Le curseur baisse le volume, le bouton haut-parleur coupe le son et « Tout couper » coupe tous les sons.
- L’icône de la barre des menus indique le volume du système sur dix niveaux. Le haut-parleur est plein quand une app émet du son et barré quand le son du système est coupé.
- Touches de volume : le niveau des apps monte avec le volume du système puis redescend avec lui ; la touche muet et « Tout couper » forment un seul état. Quand le volume du système est au maximum, continuez d’appuyer sur la touche d’augmentation pour rétablir les apps baissées ou coupées.
- Le menu ⋯ contient la langue (English, Türkçe, 简体中文, Español, हिन्दी, العربية, Français ou la langue du système), « Ouvrir à la connexion » et la commande pour quitter.
- Les réglages sont conservés après la fermeture de l’app.

## Limites

- Le son se règle par app, pas par onglet de navigateur.
- Le volume par app ne fonctionne que lorsque VolumeDeck est ouverte ; la quitter rétablit le son normal.
- Le volume peut seulement être baissé, pas dépasser 100 %.
- Une app ajustée est lue sur l’appareil de sortie par défaut, environ 22 ms plus tard que d’habitude.

## Fonctionnement

VolumeDeck surveille via Core Audio les processus qui émettent du son. Pour chaque app ajustée, elle crée un tap de processus Core Audio qui coupe la sortie d’origine, applique le gain choisi et lit le résultat sur l’appareil de sortie par défaut. Les apps à 100 % ne sont pas touchées. Aucun son n’est enregistré ni conservé.

## Développement

```sh
swift test                                      # tests
swift run VolumeDeck --dump                     # liste les processus audio (sans interface)
open -n build/VolumeDeck.app --args --popover   # ouvre la vraie fenêtre de la barre des menus
```

## Licence

[MIT](LICENSE)
