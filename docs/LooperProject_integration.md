# Documentation d'intégration – Looper Project

## Introduction

Ce document explique comment installer ExerciseLooper sur un serveur **Debian 13** ou **Windows Server 2025**, pour que le site soit accessible depuis d'autres ordinateurs du réseau. Une fois les étapes suivies, le site répond à l'adresse `http://<adresse-du-serveur>:9292`.

Pour fonctionner, l'application a besoin de trois choses sur le serveur :

- **Ruby** et **Bundler**, pour faire tourner le code et installer ses dépendances (les "gems").
- **MariaDB**, la base de données où sont stockés les exercices et les réponses.
- **Le code du projet**, récupéré depuis le dépôt GitHub.

L'application est lancée par **Puma**, le serveur web Ruby déjà prévu dans le `Gemfile`. On la configure ensuite pour qu'elle démarre toute seule quand le serveur redémarre.


## Prérequis

Avant de commencer, il faut :

- un serveur Debian 13 ou Windows Server 2025 installé, avec un accès à Internet ;
- un compte administrateur sur ce serveur (un compte qui peut utiliser `sudo` sur Debian, un compte Administrateur sur Windows) ;
- l'adresse IP du serveur, pour s'y connecter depuis un navigateur ;
- un mot de passe choisi à l'avance pour la base de données (dans ce document, il est noté `MotDePasseLooper` : **il faut le remplacer par un vrai mot de passe**).

Pour trouver l'adresse IP du serveur :

- sur Debian : taper `ip a` dans le terminal de commandes et chercher la ligne `inet` de la carte réseau (par exemple `192.168.1.50`) ;
- sur Windows : ouvrir PowerShell et taper `ipconfig`, puis lire la ligne « Adresse IPv4 ».

Le code du projet est récupéré depuis GitHub : `https://github.com/KT539/MAW11_LooperProject_V2.git`. On installe la branche `main`, qui contient la dernière version publiée.

| Élément | Valeur utilisée dans ce document |
| --- | --- |
| Nom de la base de données | `MAW11_Looper_RGK` |
| Utilisateur de la base | `looper` |
| Port du site | `9292` |
| Dossier du projet (Debian) | `/opt/looper/app` |
| Dossier du projet (Windows) | `C:\Looper` |

## Installation sur Debian 13

Toutes les commandes se tapent dans un terminal sur le serveur (directement ou en SSH), avec un compte qui a le droit d'utiliser `sudo`.

### 1. Installer les logiciels nécessaires

```bash
sudo apt update
sudo apt install -y git ruby-full ruby-bundler build-essential libmariadb-dev mariadb-server
```

Cette commande installe Git, Ruby, Bundler, MariaDB, et les outils qui servent à compiler certaines gems (`mysql2` et `puma` en ont besoin). Pour vérifier que Ruby est bien installé : `ruby -v` doit afficher une version 3.3 ou plus.

### 2. Créer un compte dédié à l'application

On crée un utilisateur `looper` qui sert uniquement à faire tourner le site. Comme ça, l'application ne tourne pas avec les droits administrateur.

```bash
sudo adduser --system --group --home /opt/looper looper
```

### 3. Récupérer le code et installer les dépendances

On ouvre un terminal « au nom » de l'utilisateur `looper`, puis on télécharge le projet et ses gems :

```bash
sudo -u looper -H bash
cd /opt/looper
git clone https://github.com/KT539/MAW11_LooperProject_V2.git app
cd app
bundle config set --local path vendor/bundle
bundle config set --local without 'development test'
bundle install
exit
```

La ligne `without 'development test'` évite d'installer les outils qui ne servent qu'aux développeurs (`rerun`, les tests). Le `bundle install` peut prendre quelques minutes. Le dernier `exit` revient au compte normal.

### 4. Créer la base de données

On ouvre la console de MariaDB en administrateur :

```bash
sudo mariadb
```

Puis, dans la console MariaDB (l'invite devient `MariaDB [(none)]>`) :

```sql
SOURCE /opt/looper/app/db/db_create.sql;
CREATE USER 'looper'@'localhost' IDENTIFIED BY 'MotDePasseLooper';
GRANT ALL PRIVILEGES ON MAW11_Looper_RGK.* TO 'looper'@'localhost';
FLUSH PRIVILEGES;
EXIT;
```

La première ligne crée la base et ses tables. Les lignes suivantes créent un utilisateur `looper` qui a accès seulement à cette base. On n'utilise pas `root` dans l'application : sur Debian, `root` ne peut se connecter qu'avec `sudo`.

**Attention :** le script `db_create.sql` supprime la base si elle existe déjà. Il ne faut le lancer qu'une seule fois, à l'installation.

Pour ajouter des exercices d'exemple (facultatif), on peut aussi lancer `SOURCE /opt/looper/app/db/demo_MAW11_Looper_RGK.sql;` juste après le premier script.

### 5. Créer le fichier `.env`

Ce fichier contient les informations de connexion à la base. Il n'est pas dans le dépôt GitHub (pour ne pas publier le mot de passe), il faut donc le créer :

```bash
sudo -u looper nano /opt/looper/app/.env
```

Y écrire :

```env
DB_HOST=localhost
DB_USERNAME=looper
DB_PASSWORD=MotDePasseLooper
DB_DATABASE=MAW11_Looper_RGK
```

Enregistrer avec `Ctrl+O` puis `Entrée`, et quitter avec `Ctrl+X`.

### 6. Faire un premier test à la main

```bash
sudo -u looper -H bash
cd /opt/looper/app
bundle exec rackup -E production -o 0.0.0.0 -p 9292
```

- `-E production` lance l'application en mode production. C'est obligatoire : en mode développement, Sinatra refuse les visiteurs qui utilisent l'adresse IP du serveur.
- `-o 0.0.0.0` accepte les connexions venant des autres ordinateurs (sinon seul le serveur lui-même peut ouvrir le site).
- `-p 9292` choisit le port.

Depuis un autre ordinateur, ouvrir `http://<adresse-du-serveur>:9292`. Si la page d'accueil s'affiche, tout fonctionne. On arrête ensuite l'application avec `Ctrl+C`, puis on tape `exit` pour revenir au compte normal.

### 7. Lancer l'application automatiquement (service systemd)

> Section rédigée avec l'aide de Claude.

Pour l'instant, l'application s'arrête dès qu'on ferme le terminal. On crée donc un **service** : c'est Debian qui s'occupe de la lancer au démarrage et de la relancer si elle plante.

```bash
sudo nano /etc/systemd/system/looper.service
```

Y écrire :

```ini
[Unit]
Description=ExerciseLooper
After=network.target mariadb.service

[Service]
User=looper
WorkingDirectory=/opt/looper/app
ExecStart=/usr/bin/bundle exec rackup -E production -o 0.0.0.0 -p 9292
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

Puis activer et démarrer le service :

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now looper
sudo systemctl status looper
```

La commande `status` doit afficher `active (running)` en vert. Pour quitter l'affichage, appuyer sur `q`.

Commandes utiles ensuite :

| Action | Commande |
| --- | --- |
| Arrêter le site | `sudo systemctl stop looper` |
| Démarrer le site | `sudo systemctl start looper` |
| Redémarrer le site | `sudo systemctl restart looper` |
| Voir les messages de l'application | `sudo journalctl -u looper -f` |

Debian 13 n'active pas de pare-feu par défaut. Si un pare-feu `ufw` a été installé, il faut ouvrir le port avec `sudo ufw allow 9292/tcp`.

## Installation sur Windows Server 2025

> Section rédigée avec l'aide de Claude, à partir de la procédure Debian.

Toutes les étapes se font avec un compte Administrateur. Quand une commande est donnée, elle se tape dans **PowerShell** (clic droit sur le menu Démarrer → « Terminal (administrateur) »).

### 1. Installer Git

1. Télécharger Git pour Windows sur `https://git-scm.com/download/win`.
2. Lancer l'installateur et garder toutes les options par défaut.

### 2. Installer Ruby

1. Aller sur `https://rubyinstaller.org/downloads/` et télécharger la dernière version **Ruby+Devkit 3.4.x (x64)**. La version « Devkit » est importante : elle contient les outils pour compiler les gems.
2. Pendant l'installation, choisir « Install for all users » et laisser cochée la case qui ajoute Ruby au `PATH`.
3. À la fin, laisser coché « Run 'ridk install' » et cliquer sur Finish.
4. Une fenêtre noire s'ouvre : taper `3` puis `Entrée` (installation de MSYS2 et des outils de compilation). Quand c'est fini, appuyer sur `Entrée` pour fermer la fenêtre.

Il faut ensuite installer la bibliothèque qui permet à la gem `mysql2` de parler à la base de données. Relancer PowerShell (pour qu'il trouve Ruby), puis taper :

```powershell
ridk exec pacman -S --noconfirm mingw-w64-ucrt-x86_64-libmariadbclient
```

Pour vérifier : `ruby -v` doit afficher une version 3.4.

### 3. Installer MariaDB

1. Télécharger MariaDB Server sur `https://mariadb.org/download/` : version stable la plus récente, système « Windows », paquet « MSI ».
2. Lancer l'installateur. À l'étape du mot de passe, choisir un mot de passe pour `root` et **le noter**. Laisser décochée l'option qui autorise `root` depuis d'autres machines.
3. Garder « Install as service » coché et le port `3306`. MariaDB démarrera alors tout seul avec Windows.

### 4. Récupérer le code et installer les dépendances

```powershell
cd C:\
git clone https://github.com/KT539/MAW11_LooperProject_V2.git Looper
cd C:\Looper
bundle config set --local path vendor/bundle
bundle config set --local without "development test"
bundle install
```

La ligne `without "development test"` évite d'installer les outils qui ne servent qu'aux développeurs. Le `bundle install` peut prendre plusieurs minutes. S'il s'arrête sur une erreur liée à `mysql2`, vérifier que la commande `ridk exec pacman ...` de l'étape 2 a bien été faite.

### 5. Créer la base de données

Dans le menu Démarrer, ouvrir « MariaDB Client » (ou « Command Prompt (MariaDB) » puis taper `mariadb -u root -p`). Entrer le mot de passe `root` choisi à l'installation, puis taper :

```sql
SOURCE C:/Looper/db/db_create.sql;
CREATE USER 'looper'@'localhost' IDENTIFIED BY 'MotDePasseLooper';
GRANT ALL PRIVILEGES ON MAW11_Looper_RGK.* TO 'looper'@'localhost';
FLUSH PRIVILEGES;
EXIT;
```

Dans le chemin du fichier, il faut bien utiliser des `/` et pas des `\`.

**Attention :** comme sur Debian, `db_create.sql` supprime la base si elle existe déjà. Il ne se lance qu'une fois, à l'installation. Pour avoir des exercices d'exemple (facultatif) : `SOURCE C:/Looper/db/demo_MAW11_Looper_RGK.sql;`.

### 6. Créer le fichier `.env`

Ouvrir le Bloc-notes, écrire le contenu suivant, puis l'enregistrer dans `C:\Looper` sous le nom `.env` :

```env
DB_HOST=localhost
DB_USERNAME=looper
DB_PASSWORD=MotDePasseLooper
DB_DATABASE=MAW11_Looper_RGK
```

**Piège fréquent :** le Bloc-notes ajoute `.txt` à la fin du nom. Dans la fenêtre « Enregistrer sous », choisir « Type : Tous les fichiers (\*.\*) » avant d'enregistrer. Pour vérifier, taper `dir -Force C:\Looper` : le fichier doit s'appeler exactement `.env`.

### 7. Faire un premier test à la main

```powershell
cd C:\Looper
bundle exec rackup -E production -o 0.0.0.0 -p 9292
```

Les options sont les mêmes que sur Debian : `-E production` pour le mode production, `-o 0.0.0.0` pour accepter les autres ordinateurs, `-p 9292` pour le port. Sur le serveur, ouvrir `http://localhost:9292` : la page d'accueil doit s'afficher. Arrêter ensuite avec `Ctrl+C`.

### 8. Ouvrir le port dans le pare-feu

Le pare-feu de Windows Server bloque le port 9292 par défaut. Pour l'ouvrir :

```powershell
New-NetFirewallRule -DisplayName "ExerciseLooper" -Direction Inbound -Protocol TCP -LocalPort 9292 -Action Allow
```

Le site est maintenant accessible depuis les autres ordinateurs à l'adresse `http://<adresse-du-serveur>:9292`.

### 9. Lancer l'application automatiquement (tâche planifiée)

Pour que le site démarre tout seul quand le serveur redémarre, on utilise le **Planificateur de tâches** de Windows.

D'abord, créer avec le Bloc-notes un fichier `C:\Looper\start_looper.bat` (même astuce « Tous les fichiers » que pour le `.env`) :

```bat
cd /d C:\Looper
bundle exec rackup -E production -o 0.0.0.0 -p 9292
```

Ensuite, créer la tâche :

1. Ouvrir le **Planificateur de tâches** (taper son nom dans le menu Démarrer).
2. Cliquer sur « Créer une tâche... » (pas « tâche de base »).
3. Onglet **Général** : nom `ExerciseLooper`, cocher « Exécuter même si l'utilisateur n'est pas connecté » et « Exécuter avec les autorisations maximales ».
4. Onglet **Déclencheurs** : Nouveau → « Au démarrage ».
5. Onglet **Actions** : Nouveau → « Démarrer un programme » → programme : `C:\Looper\start_looper.bat`.
6. Onglet **Paramètres** : décocher « Arrêter la tâche si elle s'exécute plus de 3 jours », et cocher « Si la tâche échoue, redémarrer toutes les : 1 minute ».
7. Valider avec OK et entrer le mot de passe du compte Administrateur.

Pour la lancer tout de suite sans redémarrer : clic droit sur la tâche → « Exécuter ». Pour arrêter le site : clic droit → « Terminer ».

## Mettre à jour l'application

Quand une nouvelle version est publiée sur la branche `main`, on récupère le nouveau code, on met à jour les gems, on applique les éventuelles migrations de la base, puis on redémarre le site. **On ne relance jamais `db_create.sql`** : il effacerait tous les exercices et réponses.

### Migration de la base (passage à la version 1.0.0)

Depuis la version 1.0.0, la table `answers` contient une colonne `list_input_lengths`. Une installation faite avec une version précédente doit l'ajouter une seule fois, après avoir récupéré le code et avant de redémarrer le site. Pour savoir si la colonne existe déjà, ouvrir une console MariaDB (voir les étapes ci-dessous) et taper :

```sql
USE MAW11_Looper_RGK;
SHOW COLUMNS FROM answers LIKE 'list_input_lengths';
```

Si la commande renvoie une ligne, la base est déjà à jour. Si elle ne renvoie rien, exécuter le script de migration indiqué pour chaque système. Il ajoute la colonne et conserve les réponses existantes.

### Sur Debian :

1. Récupérer le code et mettre à jour les gems :

   ```bash
   sudo -u looper -H bash
   cd /opt/looper/app
   git pull
   bundle install
   exit
   ```

2. Si la migration est nécessaire, ouvrir la console avec `sudo mariadb`, faire la vérification ci-dessus, puis taper :

   ```sql
   SOURCE /opt/looper/app/db/add_list_input_lengths.sql;
   EXIT;
   ```

3. Redémarrer le site :

   ```bash
   sudo systemctl restart looper
   ```

### Sur Windows :

1. Dans le Planificateur de tâches, clic droit sur `ExerciseLooper` → « Terminer ».
2. Dans PowerShell :

   ```powershell
   cd C:\Looper
   git pull
   bundle install
   ```

3. Si la migration est nécessaire, ouvrir « MariaDB Client » avec le compte `root`, faire la vérification ci-dessus, puis taper :

   ```sql
   SOURCE C:/Looper/db/add_list_input_lengths.sql;
   EXIT;
   ```

4. Clic droit sur la tâche → « Exécuter ».
