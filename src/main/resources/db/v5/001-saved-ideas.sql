--liquibase formatted sql
--changeset idea-support:create-saved-ideas-v1
CREATE TABLE saved_ideas (id VARCHAR(36) PRIMARY KEY, user_idx BIGINT NOT NULL, idea_id VARCHAR(36) NOT NULL, tiers VARCHAR(64) NOT NULL DEFAULT '', created_at TIMESTAMP(6) NOT NULL, CONSTRAINT uq_saved_idea_owner UNIQUE(user_idx,idea_id), CONSTRAINT fk_saved_idea_user FOREIGN KEY(user_idx) REFERENCES users(idx), CONSTRAINT fk_saved_idea_idea FOREIGN KEY(idea_id) REFERENCES ideas(id));
