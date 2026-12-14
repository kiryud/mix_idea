package com.ideasupport.infra.repository

import com.ideasupport.core.entity.SavedIdeaEntity
import org.springframework.data.jpa.repository.*
import org.springframework.data.repository.query.Param

interface SavedIdeaRepository : JpaRepository<SavedIdeaEntity, String> {
	fun findByUserIdxAndIdeaId(
		userIdx: Long,
		ideaId: String,
	): SavedIdeaEntity?

	@Query(
		"select s from SavedIdeaEntity s, IdeaEntity i where i.id = s.ideaId and i.hidden = false and s.userIdx = :userIdx " +
			"order by s.createdAt desc, s.id desc",
	)
	fun findVisible(
		@Param("userIdx") userIdx: Long,
	): List<SavedIdeaEntity>
}
