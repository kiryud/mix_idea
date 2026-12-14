package com.ideasupport.infra.repository

import com.ideasupport.core.entity.UserWordEntity
import org.springframework.data.jpa.repository.JpaRepository

interface UserWordRepository : JpaRepository<UserWordEntity, String> {
	fun findByWordIdAndUserIdx(
		wordId: String,
		userIdx: Long,
	): UserWordEntity?
}
