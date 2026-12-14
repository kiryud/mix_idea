package com.ideasupport.main.medium

import com.ideasupport.core.entity.IdeaEntity
import com.ideasupport.core.entity.SavedIdeaEntity
import com.ideasupport.infra.repository.IdeaRepository
import com.ideasupport.infra.repository.SavedIdeaRepository
import com.ideasupport.lib.annotation.MediumTest
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.dao.DataIntegrityViolationException
import java.time.Instant

@MediumTest
class SavedIdeaRepositorySpec(
	@Autowired private val saved: SavedIdeaRepository,
	@Autowired private val ideas: IdeaRepository,
) {
	private fun idea(
		key: String,
		hidden: Boolean = false,
	) = ideas.saveAndFlush(IdeaEntity(categoryId = "c", comboKey = key, title = key, content = key, hidden = hidden)).id

	@Test
	fun `내 기록만 최근 저장 순으로 조회하고 숨긴 아이디어는 뺀다`() {
		val now = Instant.now()
		val old = idea("old")
		val recent = idea("recent")
		saved.saveAndFlush(SavedIdeaEntity(userIdx = 1, ideaId = old, createdAt = now.minusSeconds(60)))
		saved.saveAndFlush(SavedIdeaEntity(userIdx = 1, ideaId = recent, createdAt = now))
		saved.saveAndFlush(SavedIdeaEntity(userIdx = 1, ideaId = idea("hidden", true), createdAt = now))
		saved.saveAndFlush(SavedIdeaEntity(userIdx = 2, ideaId = old, createdAt = now))

		assertEquals(listOf(recent, old), saved.findVisible(1).map { it.ideaId })
		assertEquals(listOf(old), saved.findVisible(2).map { it.ideaId })
	}

	@Test
	fun `같은 회원이 같은 아이디어를 두 번 저장할 수 없다`() {
		val id = idea("duplicate")
		saved.saveAndFlush(SavedIdeaEntity(userIdx = 1, ideaId = id))
		assertThrows(DataIntegrityViolationException::class.java) { saved.saveAndFlush(SavedIdeaEntity(userIdx = 1, ideaId = id)) }
	}
}
