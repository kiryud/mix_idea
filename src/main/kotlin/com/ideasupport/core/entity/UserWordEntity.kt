package com.ideasupport.core.entity

import jakarta.persistence.*
import java.time.Instant

/** 회원이 직접 추가한 단어의 주인. 단어 자체는 words에 있고 category_words에는 연결하지 않는다. */
@Entity
@Table(name = "user_words")
class UserWordEntity(
	@Id @Column(name = "word_id", length = 36) var wordId: String = "",
	@Column(name = "user_idx") var userIdx: Long = 0,
	@Column(name = "category_id", length = 36) var categoryId: String = "",
	@Column(name = "created_at") var createdAt: Instant = Instant.now(),
)
