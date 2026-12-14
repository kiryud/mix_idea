package com.ideasupport.main.app.word

import com.ideasupport.core.dto.app.word.*
import com.ideasupport.core.entity.ExcludedWordEntity
import com.ideasupport.infra.repository.ExcludedWordRepository
import com.ideasupport.lib.common.enum.INTERNAL_ERROR_CODE
import com.ideasupport.lib.common.exception.ServerErrorException
import com.ideasupport.main.app.category.CategoryComponent
import com.ideasupport.main.app.user.UserIdentityComponent
import org.springframework.dao.DataIntegrityViolationException
import org.springframework.stereotype.Service

/** 카테고리의 공용 단어를 보고 내 뽑기에서만 빼거나 되살린다. 대상 회원은 항상 토큰으로 정한다. */
@Service
class CategoryWordService(
	private val words: WordComponent,
	private val excluded: ExcludedWordRepository,
	private val categories: CategoryComponent,
	private val identity: UserIdentityComponent,
) {
	fun list(categoryId: String): GetCategoryWordsOutDto {
		val userIdx = identity.current().idx!!
		val category = categories.get(categoryId).id
		val excludedIds = words.excludedIds(category, userIdx)
		return GetCategoryWordsOutDto(words.inCategory(category).map { CategoryWordOutDto(it.id, it.text, it.id in excludedIds) })
	}

	fun setExcluded(
		wordId: String,
		input: ExcludeWordInDto,
	) {
		val userIdx = identity.current().idx!!
		val category = categories.get(input.categoryId).id
		if (input.excluded) exclude(userIdx, category, wordId) else restore(userIdx, category, wordId)
	}

	private fun exclude(
		userIdx: Long,
		category: String,
		wordId: String,
	) {
		words.validate(category, listOf(wordId))
		val drawable = words.drawable(category, userIdx)
		if (drawable.none { it.id == wordId }) return
		if (drawable.size <= WORDS_PER_DRAW) throw ServerErrorException(INTERNAL_ERROR_CODE.WORDS_MINIMUM)
		try {
			excluded.saveAndFlush(ExcludedWordEntity(userIdx = userIdx, categoryId = category, wordId = wordId))
		} catch (ex: DataIntegrityViolationException) {
			// 동시에 온 같은 요청이 먼저 저장했으므로 이미 원하는 상태다.
		}
	}

	private fun restore(
		userIdx: Long,
		category: String,
		wordId: String,
	) {
		excluded.findByUserIdxAndCategoryIdAndWordId(userIdx, category, wordId)?.let { excluded.delete(it) }
	}

	private companion object {
		const val WORDS_PER_DRAW = 3
	}
}
