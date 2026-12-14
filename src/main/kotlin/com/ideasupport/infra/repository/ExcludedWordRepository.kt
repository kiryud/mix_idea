package com.ideasupport.infra.repository

import com.ideasupport.core.entity.ExcludedWordEntity
import org.springframework.data.jpa.repository.JpaRepository

interface ExcludedWordRepository : JpaRepository<ExcludedWordEntity, String> {
	fun findByUserIdxAndCategoryIdAndWordId(
		userIdx: Long,
		categoryId: String,
		wordId: String,
	): ExcludedWordEntity?
}
