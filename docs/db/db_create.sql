-- Reference DDL for initializing ExerciseLooper.
-- The first statement deletes the database and its data before the schema is recreated.
DROP DATABASE IF EXISTS MAW11_Looper_RGK;
-- utf8mb4 supports the full Unicode range. The collation controls text comparisons.
CREATE DATABASE MAW11_Looper_RGK CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE MAW11_Looper_RGK;

-- An exercise has a title and a status in its lifecycle.
CREATE TABLE forms (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(30) NOT NULL,
    -- The application creates exercises in Building and can then publish and close them.
    status ENUM('Building', 'Answering', 'Closed')
);

-- A question belongs to one exercise and defines the expected input type.
CREATE TABLE fields (
    id INT AUTO_INCREMENT PRIMARY KEY,
    label VARCHAR(50) NOT NULL,
    type VARCHAR(30) NOT NULL,
    -- The Field model validates the list size and uses 1 for other question types.
    nb_input INT NOT NULL DEFAULT 1,
    form_id INT NOT NULL,
    -- The foreign key links each question to its exercise. Deletes and changes to the
    -- exercise ID cascade to its questions.
    CONSTRAINT fk_fields_form
        FOREIGN KEY (form_id) REFERENCES forms(id)
        ON DELETE CASCADE
        ON UPDATE CASCADE
);

-- Each row stores one answer. AI assistance was used to design the status column.
CREATE TABLE answers (
    id INT AUTO_INCREMENT PRIMARY KEY,
    -- A row contains the answer text or the entire list template, including its markers.
    answer_content VARCHAR(2000),
    -- The number of inputs is copied from the question when the answer is saved.
    nb_input INT NOT NULL DEFAULT 1,
    -- Answers in the same submission share this local time, stored to the second.
    answer_datetime DATETIME NOT NULL,
    -- MySQL calculates the status from the stored text. Ruby then identifies empty list
    -- templates when building the grid.
    status ENUM('empty', 'answered', 'answered_long')
        GENERATED ALWAYS AS (
            CASE
                WHEN answer_content IS NULL OR answer_content = '' THEN 'empty'
                -- CHAR_LENGTH counts characters. The grid can show a double check mark above
                -- 100 characters.
                WHEN CHAR_LENGTH(answer_content) > 100 THEN 'answered_long'
                ELSE 'answered'
                END
            ) STORED,
    field_id INT NOT NULL,
    -- The foreign key propagates deletes and changes to a question ID to its
    -- answers.
    CONSTRAINT fk_answers_fields
        FOREIGN KEY (field_id) REFERENCES fields(id)
        ON DELETE CASCADE
        ON UPDATE CASCADE
);
