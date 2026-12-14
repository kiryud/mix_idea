package com.ideasupport.core.entity

import jakarta.persistence.*
import java.time.Instant
import java.util.UUID

@Entity
@Table(name = "saved_ideas", uniqueConstraints = [UniqueConstraint(columnNames = ["user_idx", "idea_id"])])
class SavedIdeaEntity(
	@Id var id: String = UUID.randomUUID().toString(),
	@Column(name = "user_idx") var userIdx: Long = 0,
	@Column(name = "idea_id", length = 36) var ideaId: String = "",
	// 앱이 정한 단어 등급. 단어 순서대로 쉼표로 잇고, 없으면 빈 문자열이다.
	@Column(length = 64) var tiers: String = "",
	@Column(name = "created_at") var createdAt: Instant = Instant.now(),
)
