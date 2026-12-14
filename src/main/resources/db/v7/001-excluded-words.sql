--liquibase formatted sql
--changeset idea-support:create-excluded-words-v1
CREATE TABLE excluded_words (id VARCHAR(36) PRIMARY KEY, user_idx BIGINT NOT NULL, category_id VARCHAR(36) NOT NULL, word_id VARCHAR(36) NOT NULL, created_at TIMESTAMP(6) NOT NULL, CONSTRAINT uq_excluded_word UNIQUE(user_idx,category_id,word_id), CONSTRAINT fk_excluded_word_user FOREIGN KEY(user_idx) REFERENCES users(idx), CONSTRAINT fk_excluded_word_category FOREIGN KEY(category_id) REFERENCES categories(id), CONSTRAINT fk_excluded_word_word FOREIGN KEY(word_id) REFERENCES words(id));
