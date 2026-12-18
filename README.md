# ExerciseLooper

ExerciseLooper est une application web permettant de créer, compléter et gérer des exercices sous forme de formulaires personnalisés.

Le site servant de modèle au projet est disponible ici : https://exercice-looper.mycpnv.ch

Le projet est développé en **Ruby avec Sinatra**, utilise une base de données **MySQL** et suit une architecture **MVC**.

## Technologies utilisées

- **Backend :** Ruby 3.3+, Sinatra 4
- **Frontend :** HTML, CSS, ERB
- **Base de données :** MySQL
- **Dépendances et configuration :** Bundler, dotenv
- **Serveur :** Rack / Puma
- **Tests :** Minitest, rack-test

## Fonctionnalités

- Création et suppression d'exercices personnalisés, avec confirmation avant chaque suppression.
- Ajout, modification et suppression des champs d'un exercice en cours de création.
- Trois types de champs : texte sur une ligne (`single_line`), liste de 1 à 10 lignes (`single_line_list`) et texte multiligne (`multi_line`).
- Gestion des exercices selon trois statuts :
  - `Building` : exercice en cours de création, dont les champs peuvent être modifiés ;
  - `Answering` : exercice accessible pour la saisie des réponses ;
  - `Closed` : exercice clôturé, dont les résultats restent consultables.
- Liste des exercices regroupés par statut.
- Saisie et enregistrement des réponses pour les exercices au statut `Answering`, y compris les réponses laissées vides.
- Consultation des résultats des exercices `Answering` et `Closed` : tableau par soumission et par question, détail d'une soumission et liste des réponses à une question.
- Modification d'une soumission tant que l'exercice est au statut `Answering`.
- Affichage d'indicateurs distinguant les réponses vides, courtes et longues (plus de 100 caractères saisis, hors repères et séparateurs des listes).
- Validation des données saisies et stockage dans MySQL.


## Installation

### 1. Prérequis

- Ruby 3.3 ou supérieur
- Bundler
- MySQL

### 2. Installer les dépendances

Depuis la racine du projet :

```bash
bundle config set --local path vendor/bundle
bundle install
```

### 3. Configurer la base de données

Exécuter le script SQL suivant dans MySQL :

`db/db_create.sql`

**Attention :** ce script supprime puis recrée la base `MAW11_Looper_RGK`. Il efface donc les données déjà présentes dans cette base.

Pour ajouter des exercices d'exemple (facultatif), exécuter ensuite `db/demo_MAW11_Looper_RGK.sql`.

Créer ensuite un fichier `.env` à la racine du projet :

```env
DB_HOST=localhost
DB_USERNAME=root
DB_PASSWORD=your_password
DB_DATABASE=MAW11_Looper_RGK
```

Adapter les valeurs à la configuration locale de MySQL.

### 4. Démarrer l'application

Depuis la racine du projet :

```bash
rerun rackup
```

Le fichier `.rerun` lance automatiquement `rackup` avec Bundler pour utiliser les versions de `Gemfile.lock`.

L'application est accessible par défaut à l'adresse : **http://localhost:9292**.

Il est également possible de la lancer sans rechargement automatique :

```bash
bundle exec rackup
```

## Tests

Les tests utilisent Minitest. Les tests d'intégration créent automatiquement une base séparée, nommée comme `DB_DATABASE` suivi de `_test` : l'utilisateur MySQL du fichier `.env` doit donc avoir le droit de créer et de supprimer des bases.

Pour lancer tous les tests depuis la racine du projet :

```bash
bundle exec ruby -Itest -e 'Dir["test/*_test.rb"].each { |file| require "./#{file}" }'
```

Le détail des tests figure dans la [documentation technique](docs/LooperProject_documentation.md#9-tests-unitaires-et-tests-dintégration).

## Structure du projet

```text
.
├── backend/
│   ├── config/              # Connexion MySQL
│   ├── controllers/         # Contrôleurs Sinatra et routes HTTP
│   ├── helpers/             # Fonctions utilitaires des vues
│   ├── models/              # Modèles Form, Field, Take et Answer
│   └── views/               # Vues ERB, rangées par ressource
├── db/                      # Scripts SQL (création, migration, démonstration)
├── docs/
│   ├── architecture/        # Schéma de l'architecture
│   ├── data_models/         # MCD et MLD
│   └── project_management/  # Documents de gestion de projet
├── public/
│   └── assets/              # CSS, images et polices
├── test/                    # Tests unitaires et d'intégration
├── config.ru                # Point d'entrée Rack de l'application
├── Gemfile                  # Dépendances Ruby
└── README.md
```

## Architecture

L'application suit une architecture **MVC** :

- **Models :** `Form`, `Field`, `Take` et `Answer` gèrent les données et les opérations sur MySQL.
- **Views :** les fichiers ERB génèrent les pages HTML affichées dans le navigateur.
- **Controllers :** `ExercisesController`, `FieldsController`, `TakesController`, `ResultsController` et `PagesController` gèrent les routes HTTP et coordonnent les modèles avec les vues. `ApplicationController` rassemble les comportements communs.

## État du projet

Version actuelle : **1.0.0**. La documentation technique et la documentation d'intégration se trouvent dans le dossier [`docs/`](docs/).
