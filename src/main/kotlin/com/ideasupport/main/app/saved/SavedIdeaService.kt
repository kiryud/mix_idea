package com.ideasupport.main.app.saved

import com.ideasupport.core.dto.app.saved.*
import com.ideasupport.core.entity.SavedIdeaEntity
import com.ideasupport.infra.repository.SavedIdeaRepository
import com.ideasupport.lib.common.component.ContentPolicyComponent
import com.ideasupport.main.app.category.CategoryComponent
import com.ideasupport.main.app.guide.GuideStorageComponent
import com.ideasupport.main.app.guide.GuideTypeComponent
import com.ideasupport.main.app.idea.IdeaStorageComponent
import com.ideasupport.main.app.user.UserIdentityComponent
import org.springframework.dao.DataIntegrityViolationException
import org.springframework.stereotype.Service

/** 회원별 저장 기록. 대상 회원은 항상 토큰으로 정한다. */
@Service
class SavedIdeaService(
	private val saved: SavedIdeaRepository,
	private val ideas: IdeaStorageComponent,
	private val categories: CategoryComponent,
	private val guides: GuideStorageComponent,
	private val guideTypes: GuideTypeComponent,
	private val identity: UserIdentityComponent,
	private val policy: ContentPolicyComponent,
) {
	fun save(input: SaveIdeaInDto): SaveIdeaOutDto {
		val userIdx = identity.current().idx!!
		policy.requireInput(input.tiers.isEmpty() || (input.tiers.size == 3 && input.tiers.all { it in TIERS }))
		ideas.get(input.ideaId)
		saved.findByUserIdxAndIdeaId(userIdx, input.ideaId)?.let { return SaveIdeaOutDto(output(it), false) }
		return try {
			val row = saved.saveAndFlush(SavedIdeaEntity(userIdx = userIdx, ideaId = input.ideaId, tiers = input.tiers.joinToString(",")))
			SaveIdeaOutDto(output(row), true)
		} catch (ex: DataIntegrityViolationException) {
			SaveIdeaOutDto(output(saved.findByUserIdxAndIdeaId(userIdx, input.ideaId) ?: throw ex), false)
		}
	}

	fun list() = GetSavedIdeasOutDto(saved.findVisible(identity.current().idx!!).map { output(it) })

	/** 없는 기록을 지워도 성공으로 처리한다. 아이디어 자체는 지우지 않는다. */
	fun delete(ideaId: String) {
		saved.findByUserIdxAndIdeaId(identity.current().idx!!, ideaId)?.let { saved.delete(it) }
	}

	private fun output(row: SavedIdeaEntity): SavedIdeaOutDto {
		val idea = ideas.output(ideas.get(row.ideaId))
		return SavedIdeaOutDto(
			idea,
			categories.get(idea.categoryId).name,
			row.tiers.split(",").filter { it.isNotBlank() },
			guides.find(idea.id, guideTypes.forCategory(idea.categoryId))?.let { guides.output(it) },
			row.createdAt,
		)
	}

	private companion object {
		val TIERS = setOf("rare", "epic", "unique", "legend", "mystic")
	}
}
