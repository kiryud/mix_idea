--liquibase formatted sql
--changeset idea-support:create-user-words-v1
CREATE TABLE user_words (word_id VARCHAR(36) PRIMARY KEY, user_idx BIGINT NOT NULL, category_id VARCHAR(36) NOT NULL, created_at TIMESTAMP(6) NOT NULL, INDEX ix_user_word_owner (user_idx,category_id), CONSTRAINT fk_user_word_word FOREIGN KEY(word_id) REFERENCES words(id), CONSTRAINT fk_user_word_user FOREIGN KEY(user_idx) REFERENCES users(idx), CONSTRAINT fk_user_word_category FOREIGN KEY(category_id) REFERENCES categories(id));
