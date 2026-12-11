# ExerciseLooper — Documentation technique

Cette documentation décrit la branche `develop` au commit `b07d64b`, relevé le 11 décembre 2026. La balise `0.0.2` correspond à une prérelease antérieure.

## Accès rapide

- [Créer un exercice et gérer ses questions](#22-créer-un-exercice)
- [Publier et recueillir des réponses](#24-publier-un-exercice)
- [Consulter la grille et le détail des résultats](#26-consulter-la-grille-une-tentative-ou-une-question)
- [Modifier une réponse déjà envoyée](#27-modifier-une-réponse-déjà-envoyée)
- [Clôturer ou supprimer un exercice](#28-clôturer-ou-supprimer-un-exercice)
- [Modèle de données](#6-modèle-de-données) et [routes HTTP](#8-référence-des-routes-http)
- [Tests et scénarios de vérification](#9-vérification-du-projet)

## 1. Présentation du projet

### 1.1. Membres de la Scrum Team

#### Premier trimestre

| Nom | Rôle |
|---|---|
| Pascal Hurni | Product Owner |
| Nicolas Glassey | Scrum Master |
| Kilian Testard | Développeur |
| Ryan Bersier | Développeur |
| Gaetan Gendroz | Développeur |

#### Deuxième trimestre

| Nom | Rôle |
|---|---|
| Pascal Junod | Product Owner |
| Pascal Junod | Scrum Master |
| Kilian Testard | Développeur |
| Ryan Bersier | Développeur |
| Gaetan Gendroz | Développeur |

### 1.2. Contexte et objectif

ExerciseLooper est une application web de création, de remplissage et de gestion d’exercices sous forme de formulaires. Le projet a été développé dans le cadre du module MAW1.1. Le cahier des charges prévoyait initialement PHP. L’équipe a recréé le backend en Ruby en prenant pour référence le fonctionnement et l’interface du site modèle. [Site de référence](https://exercice-looper.mycpnv.ch)

Cette documentation s’adresse à une personne qui reprend le projet. Elle décrit les règles de gestion, la circulation des données entre le navigateur et MySQL, la structure du code et les vérifications disponibles. [Dépôt GitHub](https://github.com/KT539/MAW11_LooperProject_V2), [suivi du projet T1](project_management/LooperProject_management.xlsx), [suivi du projet T2](https://exercise-looper-rkg.atlassian.net/jira/software/projects/RGK/boards/1?filter=&groupBy=none)

## 2. Guide des fonctionnalités

### 2.1. Accueil et gestion des exercices

| Bouton de l’accueil | Page ouverte |
|---|---|
| **Create an exercise** | Formulaire de création d’un exercice. |
| **Take an exercise** | Liste des exercices ouverts aux réponses. Chaque exercice dispose d’un bouton **Take it**. |
| **Manage an exercise** | Tableau de gestion qui affiche les exercices par titre, dans les colonnes **Building**, **Answering** et **Closed**. |

Le logo permet de revenir à l’accueil depuis les pages internes. Dans le tableau de gestion, les icônes figurent à droite du titre de chaque exercice.

| Statut | Actions disponibles dans l’interface |
|---|---|
| `Building` | Ouvrir la gestion des questions avec l’icône crayon **Update**, publier avec l’icône bulle **Be ready for answers** ou supprimer après confirmation avec la corbeille. La bulle apparaît dès que l’exercice contient une question. |
| `Answering` | Ouvrir **Show results** avec l’icône graphique, ou clôturer avec l’icône **Closed**. Depuis les résultats, une tentative peut être modifiée. |
| `Closed` | Ouvrir **Show results** ou confirmer la suppression de l’exercice avec la corbeille. La consultation reste disponible après la clôture. |

### 2.2. Créer un exercice

1. Depuis l’accueil, cliquer sur **Create an exercise**.
2. Renseigner **Title**, puis cliquer sur **Create Exercise**. Le titre est obligatoire et limité à 30 caractères.
3. L’application crée un exercice vide en `Building` et ouvre directement sa page **Fields**. Pour y revenir, sélectionner l’icône **Update** de cet exercice dans **Manage an exercise**.

### 2.3. Afficher, ajouter, modifier et supprimer les questions

La page **Fields** affiche à gauche les questions de l’exercice et leur type dans l’ordre de création. À droite, le formulaire **New Field** permet d’en ajouter une.

- Pour ajouter une question, saisir son **Label**, sélectionner **Value kind** puis cliquer sur **Create Field**. Le libellé est obligatoire et limité à 50 caractères. Le type par défaut est **Single line text**. Après l’enregistrement, la page **Fields** s’affiche avec la nouvelle question.
- Pour modifier une question, cliquer sur son icône **Update**. La page **Editing Field** reprend son libellé, son type et son nombre de cases. **Update Field** enregistre les modifications et renvoie à la liste. Le lien **Retour** ouvre la liste sans enregistrer la saisie en cours.
- Pour supprimer une question, cliquer sur la corbeille à côté de son libellé, puis sur **Delete**. **Cancel** ferme la confirmation. Après la suppression, l’application revient à la page **Fields**.

| Option **Value kind** | Type enregistré | Saisie lors de la réponse |
|---|---|---|
| **Single line text** | `single_line` | Un champ texte sur une ligne. |
| **List of single lines** | `single_line_list` | De 1 à 10 champs texte, avec des repères `a)`, `b)` et ainsi de suite jusqu’à `j)`. Le réglage **Number of inputs (List of single lines)** vaut 1 par défaut. |
| **Multi-line text** | `multi_line` | Une zone de texte affichée sur deux lignes au départ, redimensionnable en largeur et en hauteur. |

L’ajout, la modification et la suppression des questions sont réservés au statut `Building`. Dans les navigateurs qui prennent en charge le sélecteur CSS `:has()`, le réglage du nombre de cases apparaît uniquement pour **List of single lines**. Le modèle force le nombre de cases à 1 pour les deux autres types.

### 2.4. Publier un exercice

La publication fait passer l’exercice de `Building` à `Answering`. Elle requiert au moins une question. Deux parcours sont disponibles.

- Depuis **Fields**, ouvrir **Complete and be ready for answers**, lire le message, puis cliquer sur **Confirm**. En l’absence de question, la confirmation renvoie une erreur 422.
- Depuis **Manage an exercise**, cliquer sur l’icône bulle de la colonne **Building**. Cette action publie l’exercice immédiatement.

L’application revient à la liste de gestion. L’exercice figure alors dans la colonne **Answering** et dans la liste **Take an exercise**.

### 2.5. Répondre à un exercice et envoyer une tentative

1. Ouvrir **Take an exercise** depuis l’accueil. La liste contient les exercices en `Answering`.
2. Cliquer sur **Take it**. La page **Your take** présente toutes les questions de l’exercice dans l’ordre de création.
3. Saisir les réponses voulues, puis cliquer sur **Save**. Toutes les réponses sont facultatives, y compris pour une tentative entièrement vide.
4. L’application enregistre une tentative datée et revient à l’accueil. Les résultats de l’exercice permettent ensuite de retrouver cette tentative.

Pour une liste, chaque repère reste à sa place, même si sa case est vide. Les deux exemples représentent respectivement une liste de trois cases partiellement remplie et une liste de trois cases entièrement vide.

```text
a) Berne / b)  / c) Lausanne
a)  / b)  / c)
```

Chaque zone de saisie a une limite HTML de 2 000 caractères. Pour une liste, le serveur applique la limite de **2 000 caractères à l’ensemble de la réponse enregistrée**, repères et séparateurs compris. Chaque clic sur **Save** suivi d’un enregistrement réussi crée une nouvelle tentative. Pour compléter la même tentative, ouvrir son détail et utiliser le bouton de modification décrit en section 2.7.

### 2.6. Consulter la grille, une tentative ou une question

Dans **Manage an exercise**, cliquer sur **Show results** pour l’exercice voulu. La grille peut défiler horizontalement. La colonne **Take** contient les dates des tentatives, de la plus ancienne à la plus récente. Les autres colonnes correspondent aux questions.

| Indicateur | Signification |
|---|---|
| Croix | Aucune réponse saisie pour cette question. Une liste entièrement vide entre dans ce cas. |
| Coche | Réponse contenant du texte, jusqu’à 100 caractères enregistrés. |
| Double coche | Réponse de plus de 100 caractères enregistrés. |

Ces indicateurs décrivent la présence et la longueur du texte. Les tentatives se consultent en cliquant sur la **date** dans la colonne **Take**. Les réponses à une question se consultent en cliquant sur le **libellé** de la colonne.

- **Détail d’une tentative.** La page présente la date, puis les libellés et les réponses de cette tentative. Une question ordinaire sans texte affiche **Aucune réponse**.
- **Détail d’une question.** La page **Take / Content** affiche le texte de cette question pour chaque tentative qui possède une ligne de réponse. Une réponse ordinaire vide laisse la cellule **Content** vide. La date permet de passer au détail de la tentative.
- **Liste vide enregistrée.** La grille affiche une croix et les deux pages de détail affichent le gabarit avec tous les repères enregistrés. Le nom de l’exercice en haut des pages de détail ramène à la grille.

Sans question, la grille indique **Cet exercice ne contient aucune question.** Avec des questions et sans soumission, elle indique **Aucune réponse enregistrée pour cet exercice.** La page d’une question sans ligne de réponse affiche **Aucune réponse enregistrée pour cette question.**

### 2.7. Modifier une réponse déjà envoyée

1. Ouvrir **Manage an exercise → Show results** pour un exercice en `Answering`.
2. Cliquer sur la **date de la tentative** à reprendre, puis sur **Modifier les réponses**.
3. Le formulaire affiche toutes les questions et les valeurs déjà enregistrées. Pour une liste, chaque valeur apparaît dans la case de son repère. Il est possible de changer ou d’effacer une valeur, ou de compléter une case laissée vide.
4. Cliquer sur **Enregistrer les modifications** pour revenir au détail de la tentative mise à jour. Le lien **Annuler** revient directement au détail et abandonne les modifications en cours.

La modification enregistre les réponses de la tentative existante. Elle remplace la date affichée par la date d’enregistrement des changements, ce qui peut déplacer la tentative dans la grille. Le bouton **Modifier les réponses** est proposé seulement en `Answering`. Les mêmes restrictions s’appliquent via l’URL du formulaire.

### 2.8. Clôturer ou supprimer un exercice

- **Clôturer.** Dans la colonne **Answering**, cliquer sur **Closed**. L’exercice passe immédiatement dans **Closed** et disparaît de **Take an exercise**. Les réponses déjà enregistrées restent consultables avec **Show results**.
- **Supprimer.** Dans la colonne **Building** ou **Closed**, cliquer sur la corbeille, puis sur **Delete** pour confirmer. **Cancel** ferme la confirmation. Une suppression confirmée efface l’exercice, ses questions et leurs réponses, puis revient à la liste de gestion. En `Answering`, l’exercice doit d’abord être clôturé.

Le cycle disponible dans l’interface est `Building → Answering → Closed`. Les formulaires d’envoi et de modification renvoient une erreur 404 pour un exercice clôturé.

## 3. Environnement d’exécution

| Élément | Rôle |
|---|---|
| Ruby 3.3 ou supérieur, Bundler | Exécution du backend et gestion des dépendances |
| Sinatra 4.2, Rack, `rackup` et Puma | Routage, rendu et service HTTP |
| HTML, ERB et CSS | Pages rendues côté serveur et ressources statiques |
| MySQL et `mysql2` | Persistance et requêtes SQL préparées dans les modèles |
| `dotenv` | Chargement de la configuration locale |
| `rerun` | Redémarrage en développement lorsque les fichiers changent |

`Gemfile` déclare les dépendances et `Gemfile.lock` fixe les versions utilisées. En développement, `.rerun` préfixe la commande surveillée par `bundle exec`. Les commandes d’installation et de lancement sont regroupées dans le [README](../README.md).

### 3.1. Configuration MySQL

`backend/config/database.rb` ouvre une connexion MySQL via le client partagé `DB`. Les variables `DB_HOST`, `DB_USERNAME`, `DB_PASSWORD` et `DB_DATABASE` identifient le serveur et la base. Elles peuvent être définies dans le fichier local `.env`. Le démarrage échoue avec une `KeyError` si une variable requise est absente.

### 3.2. Scripts SQL

| Script | Effet |
|---|---|
| [`db_create.sql`](db/db_create.sql) | Supprime et recrée `MAW11_Looper_RGK` en `utf8mb4`, puis crée les tables. À utiliser pour initialiser une base dont les données peuvent être effacées. |
| [`demo_MAW11_Looper_RGK.sql`](db/demo_MAW11_Looper_RGK.sql) | Ajoute quatre exercices, douze questions et trente-neuf réponses fictives réparties sur treize tentatives. À exécuter après le schéma. Chaque réexécution ajoute un jeu de données. Les questions de démonstration sont simples ou multilignes. |

Pour une démonstration, **Révision Ruby et MVC** permet de consulter plusieurs tentatives et de modifier les réponses. **Révision SQL** illustre les résultats d’un exercice clôturé. **Bilan de la séance** permet un nouvel envoi. **Prochain exercice HTML** est disponible pour tester la gestion de questions en construction.

Le script de création est destiné à une initialisation. Les changements de structure d’une base existante relèvent d’une migration à préparer séparément, puisque le dépôt fournit un schéma de recréation et le démarrage ouvre simplement la connexion.

## 4. Évolutions de l’architecture

Le backend a d’abord été regroupé dans `main.rb`. Le commit `b5af272` a réparti le code entre plusieurs fichiers. Le commit `d55c001` a ensuite fait évoluer l’implémentation procédurale vers les classes Ruby utilisées aujourd’hui.

## 5. Organisation du dépôt

| Emplacement | Contenu |
|---|---|
| [`config.ru`](../config.ru) | Point d’entrée Rack. Charge la configuration, les modèles et les contrôleurs. |
| [`backend/config/`](../backend/config/) | Dossier des vues et types de questions dans `constants.rb`, connexion MySQL dans `database.rb`. |
| [`backend/controller/`](../backend/controller/) | Contrôleurs Sinatra et traitements des requêtes HTTP. |
| [`backend/models/`](../backend/models/) | Modèles `Form`, `Field`, `Answer` et exception `ValidationError`. |
| [`backend/views/`](../backend/views/) | Vues ERB des exercices, formulaires, résultats et erreurs. |
| [`src/assets/`](../src/assets/) | Feuille de style, images et polices servies sous `/assets/`. |
| [`tests/`](../tests/) | Tests unitaires des modèles et scénarios d’intégration HTTP avec MySQL. |
| [`docs/`](./) | Documentation technique, schéma SQL, données de démonstration, modélisation et gestion du projet. |

`config.ru` monte `Rack::Static` pour les ressources, puis `FormsController` et `FieldsController`. `PagesController` est l’application Rack finale. Les réglages Sinatra se trouvent dans `ParentController`. `config.ru` charge `backend/helpers/view_helpers.rb`, dont les méthodes sont partagées par les contrôleurs et les vues. Le fichier historique `backend/config/settings.rb` reste hors du chargement actuel.

## 6. Modèle de données

### 6.1. Tables et relations

| Table | Colonnes et rôle |
|---|---|
| `forms` | `id` est la clé primaire. `name` est un `VARCHAR(30)` obligatoire. `status` prend l’une des valeurs `Building`, `Answering` ou `Closed` lors d’un enregistrement par l’application. |
| `fields` | `id` est la clé primaire. `label` (`VARCHAR(50)`), `type` (`VARCHAR(30)`), `nb_input` (`INT`, 1 par défaut) et `form_id` sont obligatoires. `form_id` référence `forms.id`. |
| `answers` | `id` est la clé primaire. `answer_content` est un `VARCHAR(2000)` nullable. `nb_input` (`INT`, 1 par défaut), `answer_datetime` (`DATETIME`) et `field_id` sont obligatoires. `field_id` référence `fields.id`. `status` est calculé par MySQL. |

Un exercice contient zéro à plusieurs questions. Chaque question appartient à un exercice et peut recevoir zéro à plusieurs réponses. Chaque réponse appartient à une question. Les deux clés étrangères utilisent `ON DELETE CASCADE` et `ON UPDATE CASCADE`. Supprimer un exercice supprime donc ses questions et leurs réponses.

Le script SQL fait référence pour les colonnes et les contraintes. Le diagramme historique illustre les relations, mais présente encore l’ancienne longueur de réponse et omet les colonnes `nb_input`. [Schéma SQL actuel](db/db_create.sql), [diagramme historique](data_models/Mermaid_MLD.png)

### 6.2. Statut SQL et affichage

MySQL produit `empty` pour un contenu nul ou vide, `answered_long` au-delà de 100 caractères et `answered` dans les autres cas. À la lecture, `Answer.all_for_form` compare une réponse de type liste à son gabarit vide sans tenir compte des espaces. Le statut Ruby utilisé dans la grille devient `empty` si seuls les repères sont présents. Le détail conserve le texte enregistré.

### 6.3. Reconstitution des tentatives

Une tentative est un regroupement de réponses calculé à la lecture. `Answer.result_rows_for_form` regroupe d’abord les lignes par date, puis associe les réponses de même rang pour chaque question lorsque plusieurs soumissions partagent une date. Le plus petit identifiant de réponse du groupe sert de `attempt_id` dans l’URL.

Le schéma possède trois tables. Une tentative a donc une identité reconstruite à partir des réponses et une date stockée à la seconde, ce qui peut rendre ambiguës des soumissions ou modifications simultanées. Les réponses sont datées avec `Time.now`. MySQL conserve les valeurs locales au format `DATETIME`. Les vues affichent cette heure locale avec son décalage réel, par exemple `UTC+1` en hiver et `UTC+2` en été à Zurich.

### 6.4. Écriture, modification et relecture des réponses

1. Les formulaires envoient les valeurs avec `answers[ID_DU_CHAMP]`, ou `answers[ID_DU_CHAMP][]` pour une liste. Le serveur vérifie que les identifiants appartiennent à l’exercice et valide le contenu avant l’écriture. Une valeur absente devient une chaîne vide ou le gabarit vide de la liste.
2. `Answer.create_for_form` insère une ligne par question, même vide, avec la date commune de soumission et la valeur de `fields.nb_input` copiée dans `answers.nb_input`. Les repères et le séparateur ` / ` font partie de la chaîne stockée. Le gabarit se termine par un espace après le dernier repère.
3. `Answer.update_attempt` commence par relire et verrouiller la ligne de l’exercice avec `FOR UPDATE`. Il revalide son statut, retrouve la tentative, puis met à jour ses lignes de réponse ou insère celles qui manquent. Les lignes modifiées portent la nouvelle date commune. La création et la modification se font chacune dans une transaction. En cas d’erreur d’écriture, la transaction est annulée.
4. Le formulaire de modification utilise `Answer#list_values` pour reconstituer les cases. Le texte historique sans repères est lu dans la première case. Le format présente une ambiguïté si une valeur contient textuellement le séparateur suivi du repère de la case suivante, par exemple ` / b) ` à l’intérieur de la valeur de `a)`.

Le contrôle du nombre de cases est réalisé par `Field.validated_input_count`. Le schéma stocke les deux colonnes `nb_input` avec la valeur par défaut 1. [Modèle Field](../backend/models/field.rb), [modèle Answer](../backend/models/answer.rb)

## 7. Architecture MVC

### 7.1. Répartition des responsabilités

| Composant | Responsabilité |
|---|---|
| `ParentController` | Paramètres Sinatra communs, normalisation des URL, recherche d’objets, contrôle de statut, échappement HTML et pages d’erreur. |
| `PagesController` | Affichage de l’accueil. |
| `FormsController` | Cycle de vie des exercices, soumission et modification des tentatives, consultation des résultats. |
| `FieldsController` | Affichage et gestion des questions d’un exercice en construction. |
| `Form`, `Field`, `Answer` | Validation, requêtes SQL et représentation Ruby des données. `Form` gère le cycle de vie, `Field` la définition des questions et `Answer` le stockage et le regroupement des réponses. |
| Vues ERB | Mise en page HTML et décisions d’affichage à partir des objets transmis par les contrôleurs. |

Les trois contrôleurs de routes héritent de `ParentController`, qui hérite de `Sinatra::Base`. Les modèles utilisent directement `DB` et des requêtes préparées. L’application renvoie des documents HTML, des redirections ou des pages d’erreur. Les vues reçoivent des variables d’instance comme `@form`, `@fields` et `@result_rows`. Le layout `backend/views/layout.erb` fournit le document HTML, les métadonnées, la feuille de style et l’en-tête. Chaque page renseigne `@page` pour choisir son titre et son en-tête. Les fragments ERB, notamment les validations et confirmations, sont rendus avec `layout: false`. Le helper `h` échappe les valeurs insérées dans le HTML. `format_local_datetime` fournit le même format de date aux quatre vues concernées.

### 7.2. Parcours d’une requête de réponse

1. Le navigateur envoie un formulaire HTML à la route POST d’enregistrement.
2. `FormsController` récupère l’identifiant de l’exercice et `params['answers']`, puis vérifie le statut de l’exercice.
3. `Answer` récupère les questions, valide et formate les réponses, puis exécute les requêtes préparées dans une transaction MySQL.
4. En cas de succès, le contrôleur redirige vers une page GET. Pour les résultats, il prépare les données que les vues ERB transforment en HTML.

### 7.3. Erreurs et accès

Un identifiant non numérique, un exercice ou un champ introuvable, ou une route réservée à un autre statut renvoie une erreur HTTP 404. Une `ValidationError`, par exemple un titre vide ou une réponse trop longue, renvoie un statut HTTP 422 avec la cause du rejet. Pour une erreur de saisie corrigible, l’application réaffiche le formulaire avec les valeurs envoyées. Le bandeau avec le logo permet de revenir à l’accueil, y compris sur la page d’erreur 422. Les erreurs serveur sont présentées par la vue 500.

Le module fonctionne sans gestion de comptes ni de sessions. Le statut de l’exercice et l’appartenance du champ ou de la tentative à l’exercice déterminent si l’opération est autorisée. Tant que l’exercice est ouvert, le lien de la tentative permet d’accéder à son édition. Le parcours suppose donc que les personnes ayant accès à l’interface de gestion sont autorisées à consulter et modifier les réponses. Une tentative n’est associée à aucun compte utilisateur.

### 7.4. Repères pour la maintenance

| Sujet | Point d’entrée |
|---|---|
| Liste et gestion des exercices | `FormsController`, `Form`, `exercises.html.erb` |
| Questions et types de saisie | `FieldsController`, `Field`, `FIELD_TYPES`, `fields.html.erb`, `edit.html.erb` |
| Envoi et édition des réponses | `FormsController`, `Answer.create_for_form`, `Answer.update_attempt`, `fulfillments_new.html.erb`, `answer_update.html.erb` |
| Grille et pages de détail | `Answer.result_rows_for_form`, `results.html.erb`, `attempt_results.html.erb`, `field_results.html.erb` |
| Redirections et pages d’erreur | `ParentController`, vues `error404.html.erb`, `error422.html.erb` et `error500.html.erb` |

## 8. Référence des routes HTTP

| Méthode | Route | Contrôleur | Effet |
|---|---|---|---|
| GET | `/` | Pages | Afficher l’accueil. |
| GET | `/exercises` | Forms | Lister les exercices par statut. |
| GET | `/exercises/new` | Forms | Afficher le formulaire de création. |
| POST | `/traitement` | Forms | Créer un exercice en `Building`. |
| GET | `/exercises/answering` | Forms | Lister les exercices ouverts aux réponses. |
| GET | `/exercises/:form_id/fields` | Fields | Afficher les questions et leur formulaire d’ajout. |
| POST | `/exercises/:form_id/fields` | Fields | Ajouter une question. |
| GET | `/exercises/:form_id/fields/:field_id/edit` | Fields | Afficher le formulaire d’édition d’une question. |
| POST | `/exercises/:form_id/fields/:field_id/update` | Fields | Enregistrer une modification de question. |
| POST | `/exercises/:form_id/fields/:field_id/delete` | Fields | Supprimer une question. |
| POST | `/exercises/:form_id/complete` | Forms | Publier un exercice comportant au moins une question. |
| GET | `/exercises/:form_id/fulfillments/new` | Forms | Afficher le formulaire de réponse. |
| POST | `/exercises/:form_id/fulfillments` | Forms | Enregistrer une soumission et revenir à l’accueil. |
| GET | `/exercises/:form_id/results` | Forms | Afficher la grille des résultats. |
| GET | `/exercises/:form_id/results/fields/:field_id` | Forms | Afficher les réponses d’une question. |
| GET | `/exercises/:form_id/results/:attempt_id` | Forms | Afficher le détail d’une tentative. |
| GET | `/exercises/:form_id/results/:attempt_id/edit` | Forms | Afficher le formulaire d’édition de la tentative. |
| POST | `/exercises/:form_id/results/:attempt_id/edit` | Forms | Enregistrer les réponses modifiées et revenir au détail. |
| POST | `/exercises/:form_id/closed` | Forms | Clôturer un exercice ouvert aux réponses. |
| POST | `/exercises/:form_id/delete` | Forms | Supprimer un exercice en construction ou clôturé. |

Les URL principales sont sans extension. `ParentController` supprime le suffixe à partir du premier point du dernier segment, conserve les paramètres de requête et laisse les ressources `/assets/` hors de ce traitement. La redirection est une 301 pour GET et HEAD, et une 308 pour les autres méthodes. Ainsi, `/index.html` redirige vers `/`. L’ancienne route GET `/exercises/:form_id/input` redirige aussi en 301 vers `/exercises/:form_id/fulfillments/new`.

## 9. Vérification du projet

### 9.1. Tests unitaires

Les tests Minitest des modèles s’exécutent sans MySQL. Ils vérifient les limites des titres et des libellés, les statuts, les types de questions, le format des listes de 1 à 10 cases, leur relecture et le regroupement des réponses en tentatives.

```bash
bundle exec ruby -Itests -e 'Dir["tests/{form,field,answer}_tests.rb"].sort.each { |file| require_relative file }'
```

### 9.2. Tests d’intégration

Les tests d’intégration chargent `config.ru` et envoient les requêtes via Rack::Test. Ils couvrent le parcours de création et de réponse, les trois vues de résultats, les données invalides, les contraintes de statut, les identifiants erronés et les suppressions en cascade.

`tests/integration_helper.rb` utilise `TEST_DB_DATABASE` si cette variable est définie, sinon `DB_DATABASE` suivi de `_test`. Le helper lit `DB_DATABASE` dans les deux cas. Le suffixe `_test` est obligatoire. Le script de création est appliqué à cette base dédiée à chaque lancement et les tables sont vidées avant chaque scénario. Le compte MySQL de test doit pouvoir recréer cette base.

```bash
bundle exec ruby tests/integration_tests.rb
```

### 9.3. Recette fonctionnelle

| Parcours | Action à reproduire | Résultat attendu |
|---|---|---|
| Création et reprise d’un exercice | Créer un titre, revenir à l’accueil, puis rouvrir l’exercice depuis **Manage an exercise**. | La création mène à **Fields**. L’exercice figure en `Building` et son crayon rouvre ses questions. |
| Gestion des questions | Créer une question de chaque type. Modifier le libellé et le nombre de cases d’une liste. Supprimer une autre question. | La liste des questions reflète chaque changement. L’édition reprend les valeurs déjà enregistrées. |
| Publication | Tenter de publier un exercice vide depuis **Fields**, puis ajouter une question et publier. | La première action renvoie 422. Après publication, l’exercice est visible dans **Answering** et dans **Take an exercise**. |
| Envoi et lecture des résultats | Envoyer une tentative avec une liste partiellement remplie et une autre avec toutes ses cases vides. Ouvrir une date, puis un libellé de question. | Les tentatives sont datées. Les valeurs restent aux bons repères. Le détail de la liste vide affiche son gabarit et la grille affiche une croix. |
| Modification d’une réponse | Ouvrir une tentative antérieure. Changer une valeur, essayer **Annuler**, puis rouvrir et enregistrer une modification après quelques secondes. | Annuler conserve la valeur précédente. Enregistrer met à jour le texte et la date dans les résultats. Le nombre de tentatives reste identique. |
| Clôture | Clôturer l’exercice, consulter ses résultats et ouvrir à nouveau les URL de saisie ou d’édition. | Les résultats restent visibles. Les URL de saisie et d’édition renvoient 404. |
| Suppression | Ouvrir la corbeille d’un exercice de test clôturé, cliquer sur **Cancel**, puis rouvrir et cliquer sur **Delete**. | **Cancel** conserve les données. **Delete** supprime l’exercice, ses questions et ses réponses. |
| Compatibilité des liens | Ouvrir `/exercises.html`, puis une ancienne URL `/exercises/:form_id/input` pour un exercice ouvert. | Le navigateur est redirigé vers la liste sans extension, puis vers le formulaire actuel pour le second lien. |
