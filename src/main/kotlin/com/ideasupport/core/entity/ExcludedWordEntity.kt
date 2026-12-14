package com.ideasupport.core.entity

import jakarta.persistence.*
import java.time.Instant
import java.util.UUID

/** 회원이 자기 뽑기에서 뺀 카테고리 단어. */
@Entity
@Table(name = "excluded_words", uniqueConstraints = [UniqueConstraint(columnNames = ["user_idx", "category_id", "word_id"])])
class ExcludedWordEntity(
	@Id @Column(length = 36) var id: String = UUID.randomUUID().toString(),
	@Column(name = "user_idx") var userIdx: Long = 0,
	@Column(name = "category_id", length = 36) var categoryId: String = "",
	@Column(name = "word_id", length = 36) var wordId: String = "",
	@Column(name = "created_at") var createdAt: Instant = Instant.now(),
)
