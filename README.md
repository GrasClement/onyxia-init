Script d'init pour services VSCode Onyxia (SSPCloud).

À renseigner dans Onyxia (Mon compte > Configuration du service > Script d'initialisation) :
`https://raw.githubusercontent.com/GrasClement/onyxia-init/main/init.sh`

Ce qu'il fait à chaque démarrage (idempotent, tourne en root) :

- réglages et extensions code-server (ruff, basedpyright, Jupyter, Claude Code…) ;
- uv, `git push.autoSetupRemote` ;
- `gh` installé et authentifié sans login : `GH_TOKEN` = jeton Git d'Onyxia. **Prérequis** : un jeton GitHub
  (fine-grained, accès à mes dépôts : Contents et Pull requests en écriture, Metadata en lecture) enregistré
  dans Onyxia, Mon compte > Git ; sans lui, `gh auth login` reste à faire à la main ;
- Claude Code (installeur natif), `~/.local/bin` dans le PATH ;
- `uv sync` des dépôts de `~/work` ;
- config Claude Code : clone `claude-setup` (privé) dans `~/work` s'il manque et lance son `install.sh`
  (`~/.claude` persistant dans `~/work/.claude-home`).

Aucun secret dans ce dépôt public : les jetons viennent de l'environnement injecté par Onyxia.
