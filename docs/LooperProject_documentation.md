# ExerciseLooper — Documentation technique

**Version :** `1.0.0`  
**Module :** MAW11 — Exercise Looper  
**Dépôt GitHub :** https://github.com/KT539/MAW11_LooperProject_V2  
**Statut :** Première release ; cette version est prête à être mise en production, mais n'est pas encore déployée.

---

## 1. Présentation du projet

### 1.1. Membres de la Scrum Team

| Nom | Rôle |
|---|---|
| Pascal Hurni | Product Owner |
| Nicolas Glassey | Scrum Master |
| Kilian Testard | Développeur |
| Ryan Bersier | Développeur |
| Gaetan Gendroz | Développeur |

### 1.2. Contexte et objectifs

Le projet Looper est une application web de création, de remplissage et de gestion d'exercices sous forme de formulaires, développé dans le cadre du cours MAW11. L'objectif du projet est de reproduire à l'identique le site modèle <https://exercice-looper.mycpnv.ch>, en recréant entièrement le backend de l'application en Ruby.  
À noter que le cahier des charges prévoyait initialement de développer le projet avec PHP.

### 1.3. Périmètre fonctionnel de la version 1.0.0

L'application permet de créer des exercices, d'y ajouter des questions, de modifier ou supprimer ces questions, d'ouvrir un exercice aux réponses, de recueillir des tentatives, de consulter et de modifier une tentative tant que l'exercice est ouvert, d'afficher les résultats par tentative ou par question, de clôturer et de supprimer des exercices. Chaque suppression demande une confirmation.

Chaque exercice possède l'un des trois statuts suivants :

| Statut | Signification | Actions principales dans l'interface |
|---|---|---|
| `Building` | Exercice en cours de construction | Ajouter, modifier et supprimer des champs ; ouvrir l'exercice aux réponses |
| `Answering` | Exercice ouvert aux réponses | Remplir l'exercice, consulter les résultats, clôturer l'exercice |
| `Closed` | Exercice clôturé | Consulter les résultats, supprimer l'exercice |

L'interface est en anglais. Les questions de type `single_line` affichent une case de saisie. Le type `single_line_list` affiche de 1 à 10 cases repérées de `a)` à `j)`. Le type `multi_line` affiche une zone de texte.

### 1.4. Objet de ce document

Ce document décrit **le fonctionnement du code existant**. Il doit permettre à un successeur de mettre en place le projet, de trouver le bon fichier à modifier, de comprendre le cheminement d'une requête HTTP jusqu'à MySQL, et de connaître les principales limites techniques avant toute évolution.


## 2. Stack technique et environnement

| Élément | Technologie | Utilisation |
|---|---|---|
| Langage serveur | Ruby 3.3 ou supérieur | Langage du backend de l'application |
| Microframework web | Sinatra 4 | Contrôleurs, routes HTTP, rendu ERB |
| Interface utilisateur | HTML, CSS et ERB | Génération des pages |
| Serveur et interface HTTP | Rack, `rackup`, Puma | Démarrage et traitement des requêtes |
| Persistance | MySQL avec `mysql2` | Stockage des exercices, champs et réponses |
| Configuration | `dotenv` | Chargement des paramètres depuis `.env` |
| Gestion des dépendances | Bundler | Installation des gems |
| Rechargement en développement | `rerun` | Relancement automatique de l'application |
| Tests | Minitest, `minitest-mock`, `rack-test` | Tests unitaires et tests d'intégration |
| IDE utilisé | RubyMine | Développement |
| Outil de versioning | Git et GitFlow | Versioning du projet, gestion des branches de développement |
| Systèmes utilisés | Windows 11, Ubuntu, Fedora | Environnements de développement de l'équipe |

L'application ne dispose pas d'une API JSON séparée : les contrôleurs renvoient principalement des pages ERB ou des redirections HTTP. Le serveur réalise directement les opérations MySQL au moyen de requêtes SQL écrites dans les modèles, sans ORM.

## 3. Installation de l'environnement de développement

### 3.1. Prérequis

Installer Ruby (version 3.3 minimum), Bundler, et un serveur MySQL. RubyMine est l'IDE utilisé pendant le projet, mais n'est pas indispensable au fonctionnement.

### 3.2. Récupération et dépendances

Cloner le dépôt Git de l'équipe, puis se placer à sa racine. Installer les gems déclarées dans le `Gemfile` :

```bash
bundle config set --local path vendor/bundle
bundle install
```

### 3.3. Initialisation MySQL

Importer `db/db_create.sql` dans MySQL. Par exemple, à partir du dossier racine :

```bash
mysql -u root -p < db/db_create.sql
```

**Attention :** le script exécute `DROP DATABASE IF EXISTS MAW11_Looper_RGK` puis recrée cette base. Il détruit donc toutes les données qui s'y trouvent. Ne jamais l'exécuter sur une base à préserver.

Créer ensuite un fichier `.env` à la racine :

```dotenv
DB_HOST=localhost
DB_USERNAME=root
DB_PASSWORD=your_password
DB_DATABASE=MAW11_Looper_RGK
```

Adapter ces valeurs à l'instance MySQL locale. 

### 3.4. Démarrage

Depuis le dossier racine :

```bash
bundle exec rackup
```

Ou, avec redémarrage automatique pendant le développement :

```bash
bundle exec rerun -- rackup
```

L'adresse habituelle est <http://localhost:9292>. Les commandes simplifiées `rackup ` et `rerun rackup` sont également possibles si les exécutables des gems sont accessibles dans le `PATH`.

### 3.5. Vérification manuelle minimale

Après lancement, accéder à `/`, créer un exercice, ajouter un champ, passer l'exercice en `Answering`, répondre puis ouvrir les résultats. Cette vérification confirme le fonctionnement du flux navigateur → contrôleur → modèle → base de données → vue. Les tests automatisés, plus complets, sont décrits à la [section 9](#9-tests-unitaires-et-tests-dintégration).


## 4. Conception et évolutions architecturales

Le projet a subi trois refactors complets :  

- Le code a dans un premier temps été écrit sous la forme d'un bloc monolithique, rassemblé dans un fichier main.rb. Le commit `b5af272` de la branche `develop` a refactor le projet en lui donnant son architecture actuelle.
- Le projet a débuté en "ooless". Le commit `d55c001` de la branche `develop` a refactor le code en orienté objet.
- Avant la version 1.0.0, le code a été réorganisé (commit `e08d05a`, pull request #17) : création du modèle `Take`, découpage de l'ancien `FormsController` en `ExercisesController`, `TakesController` et `ResultsController`, renommage des dossiers selon les conventions Ruby (`controllers/`, `public/`, `test/`, `db/`). Les requêtes de lecture d'une tentative ou d'une question ont ensuite été ciblées pour ne plus charger toutes les réponses d'un exercice (pull request #18).

## 5. Architecture et organisation du dépôt

### 5.1. Vue générale

La version 1.0.0 suit l'architecture suivante :

```text
ExerciseLooper/
├── backend/
│   ├── config/
│   │   └── database.rb               # Connexion MySQL par thread et middleware Rack
│   ├── controllers/
│   │   ├── application_controller.rb # Réglages communs, pages d'erreur, recherche d'exercices/champs
│   │   ├── pages_controller.rb       # Page d'accueil
│   │   ├── exercises_controller.rb   # Liste, création et statuts des exercices
│   │   ├── fields_controller.rb      # Gestion des champs
│   │   ├── takes_controller.rb       # Saisie, affichage et modification des tentatives
│   │   └── results_controller.rb     # Résultats d'un exercice
│   ├── helpers/
│   │   └── view_helpers.rb           # Échappement HTML et format des dates
│   ├── models/
│   │   ├── form.rb
│   │   ├── field.rb
│   │   ├── take.rb
│   │   ├── answer.rb
│   │   └── validation_error.rb
│   └── views/                        # Vues ERB, rangées par ressource
├── db/                               # Scripts SQL : création, migration, démonstration
├── docs/
│   ├── architecture/                 # Schéma de l'architecture (draw.io et PNG)
│   ├── data_models/                  # MCD et MLD (draw.io et PNG)
│   └── project_management/           # Documents de gestion de projet
├── public/assets/                    # CSS, logo et polices
├── test/                             # Tests unitaires et d'intégration (Minitest)
├── config.ru                         # Point d'entrée Rack
├── Gemfile                           # Dépendances
└── README.md                         # Présentation et commandes rapides
```

### 5.2. Point d'entrée et démarrage

`config.ru` charge Bundler, dotenv, Sinatra, le connecteur MySQL, puis la connexion, les modèles, les helpers et les contrôleurs. Il installe les ressources statiques avec Rack et assemble les contrôleurs :

```ruby
use Rack::Static, urls: ['/assets'], root: File.expand_path('public', __dir__)
use DatabaseConnection
use ExercisesController
use TakesController
use ResultsController
use FieldsController
run PagesController
```

L'ordre de cette configuration est important : il détermine la chaîne de middleware Rack. Une requête qui ne correspond à aucune route d'un contrôleur est transmise au suivant ; `PagesController`, en dernier, affiche la page 404 des adresses inconnues.

`backend/config/database.rb` définit l'objet global `DB`, qui ouvre une connexion MySQL par thread du serveur, et le middleware `DatabaseConnection`, qui remplace avant chaque requête une connexion fermée par MySQL.

### 5.3. Schéma de l'architecture en couches

Le schéma suivant montre le trajet d'une requête, du navigateur jusqu'à la base de données, ainsi que les éléments annexes (ressources statiques, vues, configuration, scripts SQL et tests). La source modifiable se trouve dans `docs/architecture/LooperProject_Architecture.drawio`.

![Architecture en couches](architecture/LooperProject_Architecture.drawio.png)

## 6. Modèles de données

Les sources modifiables des deux schémas se trouvent dans `docs/data_models/` (fichiers `.drawio`, à ouvrir avec draw.io).

### 6.1. Modèle conceptuel de données (MCD)

Le MCD décrit les entités manipulées par l'application (exercice, question, tentative, réponse) et leurs associations, indépendamment de la base de données.

![Modèle conceptuel de données](data_models/LooperProject_MCD.drawio.png)

### 6.2. Modèle logique de données (MLD)

Le MLD décrit les tables MySQL, leurs colonnes, leurs types et leurs contraintes, tels que créés par `db/db_create.sql`.

![Modèle logique de données](data_models/LooperProject_MLD.drawio.png)

### 6.3. Script SQL de référence

Le script SQL de création de la base se trouve dans `db/db_create.sql`. Pour une base existante, `db/add_list_input_lengths.sql` ajoute la colonne de longueur des cases en conservant les données. Les étapes figurent dans la section « Mettre à jour l'application » de la [documentation d'intégration](LooperProject_integration.md#mettre-à-jour-lapplication).

## 7. Architecture MVC

### 7.1. Principe de séparation des responsabilités

Le projet suit une architecture **Model–View–Controller (MVC)**, adaptée à Sinatra :

- **Modèle (Model) :** représente les entités métier, valide certaines données et dialogue avec MySQL.
- **Vue (View) :** construit le HTML à partir des données préparées par le contrôleur ; les vues utilisent le moteur ERB.
- **Contrôleur (Controller) :** reçoit une requête HTTP, récupère ses paramètres, invoque les modèles et renvoie une page, une redirection ou une erreur.

Il s'agit d'une séparation pragmatique : les modèles contiennent à la fois de la logique métier et les requêtes SQL ; les contrôleurs contiennent aussi des vérifications liées aux statuts. Le code ne comporte pas de couche métier indépendante.

### 7.2. Contrôleurs

| Classe | Fichier | Responsabilités principales |
|---|---|---|
| `ApplicationController` | `application_controller.rb` | Configuration commune de Sinatra, pages d'erreur 404/422/500, recherche d'exercices/champs, gestion des `ValidationError` |
| `PagesController` | `pages_controller.rb` | Accueil `/` |
| `ExercisesController` | `exercises_controller.rb` | Liste, création, publication, clôture et suppression des exercices |
| `FieldsController` | `fields_controller.rb` | Affichage, ajout, édition et suppression des champs |
| `TakesController` | `takes_controller.rb` | Saisie d'une tentative, affichage et modification d'une tentative |
| `ResultsController` | `results_controller.rb` | Tableau des résultats et réponses à une question |

`ApplicationController` hérite de `Sinatra::Base`, les autres contrôleurs héritent de `ApplicationController`. Il fournit les méthodes communes suivantes :

- `id_param!(name, message)` renvoie l'identifiant présent dans l'URL, ou une réponse HTTP 404 s'il n'est pas numérique ;
- `find_form!` et `find_field!` cherchent l'exercice ou le champ de l'URL et renvoient une 404 s'il est introuvable ; `find_field!` vérifie aussi l'appartenance du champ à l'exercice ;
- `find_form_with_status!(*statuses)` renvoie une 404 si l'exercice n'est pas dans l'un des statuts autorisés pour l'action ;
- `render_validation_error(error, form_view)` réaffiche le formulaire concerné avec le message d'erreur, ou affiche la page d'erreur 422 si aucun formulaire n'est donné ;
- `render_error_page(status_code, message)` affiche la page d'erreur commune, dont les textes sont définis dans `ERROR_PAGES`.

`TakesController` ajoute `find_take!`, qui fait la même vérification pour une tentative.

Une erreur de validation renvoie un statut **HTTP 422** avec un message en anglais. Les formulaires de création et de modification réaffichent les valeurs saisies. Les routes utilisent principalement des redirections après les requêtes POST, suivant le modèle *Post/Redirect/Get*.

### 7.3. Modèles

**`Form` — `backend/models/form.rb`**

Représente un exercice. Principales méthodes : `Form.all`, `Form.with_status(status)`, `Form.find(id)`, `Form.create(name)`, `fields`, `takes`, `building?`, `answering?`, `publish`, `update_status(status)` et `delete`. `Form.validate!` vérifie que le titre n'est pas vide et ne dépasse pas 30 caractères (`Form::MAX_NAME_LENGTH`) ; `update_status` vérifie que le statut fait partie de `Form::STATUSES`. Un exercice est toujours créé au statut `Building`, et `publish` refuse de le passer en `Answering` s'il n'a aucun champ.

**`Field` — `backend/models/field.rb`**

Représente une question attachée à un exercice. Méthodes principales : `Field.all_for_form(form_id)`, `Field.find(field_id, form_id)`, `Field.create(...)`, `Field.validate!(...)`, `Field.validate_input_count!(type, value)`, `update(...)`, `single_line_list?` et `delete`. Le label est obligatoire et limité à 50 caractères (`Field::MAX_LABEL_LENGTH`) ; le type doit faire partie de `Field::TYPES`. Une liste compte de 1 à 10 cases (`Field::MAX_LIST_INPUTS`) ; les autres types en ont toujours une seule.

**`Take` — `backend/models/take.rb`**

Représente une tentative, c'est-à-dire une soumission complète d'un exercice. Méthodes principales : `Take.all_for_form(form_id)` (une ligne par tentative, avec ses réponses), `Take.find(take_id, form_id)`, `Take.create(form_id, values)` et `Take.update(form_id, take_id, values)`. La création et la modification valident les réponses de tous les champs de l'exercice, puis s'exécutent dans une transaction ; la modification verrouille l'exercice pour qu'il ne puisse pas être clôturé pendant l'enregistrement, et remplace la date de la tentative par celle de la modification.

**`Answer` — `backend/models/answer.rb`**

Représente une réponse à un champ. Méthodes principales : `Answer.all_for_form(form_id, take_id: nil, field_id: nil)` (les deux filtres facultatifs limitent la lecture à une tentative ou à une question), `Answer.validate_rows!(fields, values)`, `Answer.save_all(take_id, rows)`, `Answer.list_marker(index)`, `Answer.list_text_limit(input_count)`, `empty?`, `long?`, `list_values(input_count)` et `detail_content`. La validation refuse les identifiants de questions étrangers à l'exercice et limite chaque réponse à 2 000 caractères (`Answer::MAX_CONTENT_LENGTH`). Une liste trop longue lève `Answer::ListLengthError`, qui indique pour chaque liste le nombre de caractères à retirer. Pour les listes, les 2 000 caractères incluent les repères et les séparateurs enregistrés en base. Le tableau de résultats compte uniquement le contenu saisi pour distinguer une réponse courte (jusqu'à 100 caractères) d'une réponse longue. Une liste sans contenu saisi apparaît comme vide. `ValidationError` est une exception métier dédiée aux erreurs de validation.

Pour une réponse de type liste, `answers.answer_content` stocke le texte au format `a) Hello / b) World`. La colonne `list_input_lengths` contient une longueur en caractères Unicode par case, séparée par des virgules. Par exemple, `5,5` correspond à deux cases de cinq caractères. Ces longueurs permettent de restituer chaque réponse dans la bonne case quand elle contient un texte comme ` / b) `. Les réponses enregistrées avant cette modification se relisent avec le découpage historique. Si le texte ancien est ambigu, son découpage d'origine ne peut pas être retrouvé automatiquement.

### 7.4. Vues et communication avec les contrôleurs

Les vues se trouvent dans `backend/views/` et partagent le gabarit `layout.erb`.

| Vue ou dossier | Rôle |
|---|---|
| `index.html.erb` | Accueil |
| `exercises/` | Liste, création et choix d'un exercice auquel répondre |
| `fields/` | Gestion et modification des questions ; `field_inputs.erb` contient les champs communs à la création et à la modification |
| `takes/` | Saisie, modification et consultation des réponses d'une soumission ; `answer_inputs.erb` contient les cases de réponse communes à la saisie et à la modification |
| `results/` | Tableau des résultats et réponses par question |
| `errors/` | Page d'erreur commune (`show.html.erb`) pour les erreurs 404, 422 et 500 |
| `shared/` | Fragments réutilisés pour les confirmations de suppression et les messages de validation |

Les contrôleurs transmettent leurs données aux templates à l'aide de **variables d'instance Ruby**, par exemple `@form`, `@fields` ou `@takes`. ERB interprète les expressions `<%= ... %>` et les insère dans le HTML. La méthode `h(...)` échappe les valeurs destinées au HTML. 

### 7.5. Flux général d'une requête

```text
Navigateur
    |  requête HTTP GET ou POST
    v
Rack / config.ru
    |  sélection du contrôleur Sinatra
    v
Controller
    |  lit params, recherche les objets, vérifie les cas courants
    v
Model (Form / Field / Take / Answer)
    |  SQL préparé via mysql2 / DB
    v
MySQL
    |  enregistrements / résultat SQL
    v
Model → Controller
    |  objets Ruby / variables d'instance
    v
Vue ERB → HTML → navigateur
    ou redirection / erreur HTTP
```


## 8. Référence des routes HTTP

| Méthode | Route | Contrôleur | Effet |
|---|---|---|---|
| GET | `/` | Pages | Accueil |
| GET | `/exercises` | Exercises | Liste par statut |
| GET | `/exercises/new` | Exercises | Formulaire de création |
| POST | `/exercises` | Exercises | Créer un exercice |
| GET | `/exercises/answering` | Exercises | Exercices ouverts aux réponses |
| POST | `/exercises/:form_id/complete` | Exercises | Passer en `Answering` |
| POST | `/exercises/:form_id/close` | Exercises | Passer en `Closed` |
| POST | `/exercises/:form_id/delete` | Exercises | Supprimer l'exercice |
| GET | `/exercises/:form_id/fields` | Fields | Gérer les champs |
| POST | `/exercises/:form_id/fields` | Fields | Ajouter un champ |
| GET | `/exercises/:form_id/fields/:field_id/edit` | Fields | Éditer un champ |
| POST | `/exercises/:form_id/fields/:field_id/update` | Fields | Enregistrer sa modification |
| POST | `/exercises/:form_id/fields/:field_id/delete` | Fields | Supprimer un champ |
| GET | `/exercises/:form_id/takes/new` | Takes | Afficher le formulaire de réponse |
| POST | `/exercises/:form_id/takes` | Takes | Enregistrer une soumission |
| GET | `/exercises/:form_id/takes/:take_id` | Takes | Afficher les réponses d'une soumission |
| GET | `/exercises/:form_id/takes/:take_id/edit` | Takes | Afficher le formulaire de modification |
| POST | `/exercises/:form_id/takes/:take_id/update` | Takes | Enregistrer les réponses modifiées |
| GET | `/exercises/:form_id/results` | Results | Afficher le tableau des résultats |
| GET | `/exercises/:form_id/results/fields/:field_id` | Results | Afficher les réponses à une question |

Des redirections HTTP permettent de gérer certaines anciennes URL (notamment `/index.html`, `/exercises.html`, `/exercises/new.html`, `/exercises/answering.html`, `/exercises/:form_id/input`, `/exercises/:form_id/fields.html` et `/exercises/:form_id/results.html`) en les renvoyant vers les URL actuelles.


## 9. Tests unitaires et tests d'intégration

**Tests de validation des données**

Le projet utilise des tests unitaires avec Minitest afin de vérifier que les données transmises aux modèles respectent les règles de validation définies par l'application. Les validations sont testées indépendamment de la base de données, afin de vérifier le comportement des modèles sans requêtes SQL.

Les tests unitaires couvrent les modèles suivants :

- `Form` : titre de l'exercice (non vide, nettoyé des espaces, 30 caractères maximum), refus d'un statut invalide, refus de publier un exercice sans champ.

- `Field` : libellé du champ (non vide, 50 caractères maximum) et type de valeur autorisé.

- `Answer` : format des réponses, correspondance avec les champs de l'exercice, longueur (2 000 caractères maximum, repères et séparateurs compris pour les listes), enregistrement et relecture des listes case par case.

- `Take` : regroupement des réponses par tentative, y compris pour deux tentatives enregistrées à la même date.

Les tests vérifient également certains comportements des modèles, comme la conversion des valeurs nil en chaînes vides et la distinction entre les réponses vides, courtes et longues (plus de 100 caractères). Lorsqu'une donnée ne respecte pas les règles définies, le modèle déclenche une `ValidationError`. Les tests de `Take` remplacent la lecture en base par des données simulées (`minitest-mock`) ; aucun test unitaire n'a besoin de MySQL.

**Tests d'intégration**

En complément des tests unitaires, des tests d'intégration vérifient le fonctionnement de l'application dans son ensemble : requête HTTP, route Sinatra, modèle, base de données MySQL et rendu de la vue. Ils utilisent Minitest avec la gem rack-test, qui envoie des requêtes directement à l'application (chargée depuis `config.ru`) sans démarrer de serveur.

Ces tests s'exécutent sur une base de données dédiée, distincte de la base de développement. Son nom est celui de `DB_DATABASE` suivi de `_test` (par exemple `MAW11_Looper_RGK_test`). Elle est recréée automatiquement à chaque lancement à partir de `db/db_create.sql`, et ses tables sont vidées avant chaque test. Par sécurité, les tests refusent de s'exécuter si le nom de la base ne se termine pas par `_test`. L'utilisateur MySQL défini dans le fichier `.env` doit donc avoir le droit de créer et de supprimer des bases de données.

Les tests couvrent les scénarios principaux suivants :

- Parcours complet d'un exercice : création, ajout d'un champ, passage en `Answering`, envoi d'une réponse et enregistrement de celle-ci en base.

- Affichage des résultats : tableau des résultats, détail d'une tentative et réponses à une question, avec les dates affichées dans le fuseau horaire local.

- Listes : limite de 2 000 caractères avec conservation des valeurs saisies, réponses contenant un séparateur (` / b) `) restituées dans la bonne case, classement court/long selon le contenu saisi uniquement.

- Données invalides : un titre vide, un champ invalide ou une réponse trop longue renvoie une erreur 422, sans qu'aucune donnée ne soit enregistrée, et le formulaire réaffiche les valeurs saisies. La page d'erreur 422 ne propose un lien de retour que vers une page du site.

- Respect des statuts : un exercice n'accepte des réponses qu'en `Answering`, ses champs ne peuvent être ajoutés ou modifiés qu'en `Building`, et une tentative ne peut être modifiée que tant que l'exercice est ouvert. Dans les autres cas, l'application renvoie une erreur 404.

- Identifiants invalides : un exercice inexistant, un identifiant non numérique, ou un champ ou une tentative appartenant à un autre exercice renvoie une erreur 404, sans modification des données.

- Suppression : les boutons de suppression ouvrent d'abord une confirmation, et la suppression d'un exercice entraîne celle de ses champs, tentatives et réponses, sans affecter les autres exercices.

- Lectures ciblées : la page d'une tentative, la page d'une question et la liste des exercices ouverts n'affichent que les données demandées.

- Robustesse : plusieurs soumissions simultanées sont toutes enregistrées, et l'application se reconnecte si MySQL a fermé la connexion.

**Exécution des tests :**

Depuis la racine du projet, pour lancer tous les tests :

```bash
bundle exec ruby -Itest -e 'Dir["test/*_test.rb"].each { |file| require "./#{file}" }'
```

Ou un seul fichier de tests :

```bash
bundle exec ruby -Itest test/form_test.rb
bundle exec ruby -Itest test/field_test.rb
bundle exec ruby -Itest test/answer_test.rb
bundle exec ruby -Itest test/integration_test.rb
```
