-- Run once on the selected Looper database.
ALTER TABLE answers
    ADD COLUMN list_input_lengths VARCHAR(49) DEFAULT NULL;
