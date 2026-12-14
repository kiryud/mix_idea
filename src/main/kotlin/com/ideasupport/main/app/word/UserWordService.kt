package com.ideasupport.main.app.word

import com.ideasupport.core.dto.app.word.*
import com.ideasupport.lib.common.component.ContentPolicyComponent
import com.ideasupport.lib.common.component.RequestLimitComponent
import com.ideasupport.lib.common.enum.INTERNAL_ERROR_CODE
import com.ideasupport.lib.common.exception.ServerErrorException
import com.ideasupport.main.app.category.CategoryComponent
import com.ideasupport.main.app.user.UserIdentityComponent
import org.springframework.dao.DataIntegrityViolationException
import org.springframework.stereotype.Service

/** 회원이 직접 추가한 단어. 대상 회원은 항상 토큰으로 정한다. */
@Service
class UserWordService(
	private val mine: UserWordComponent,
	private val words: WordComponent,
	private val categories: CategoryComponent,
	private val identity: UserIdentityComponent,
	private val policy: ContentPolicyComponent,
	private val limits: RequestLimitComponent,
) {
	fun add(input: AddUserWordInDto): WordOutDto {
		val userIdx = identity.current().idx!!
		val text = policy.normalize(input.text)
		policy.requireInput(text.isNotBlank() && text.length <= MAX_LENGTH)
		policy.check(text)
		val category = categories.get(input.categoryId)
		limits.check("word", userIdx)
		if (words.forUser(category.id, userIdx).any { policy.key(it.text) == policy.key(text) }) throw duplicate()
		return try {
			mine.save(userIdx, category.id, text).let { WordOutDto(it.id, it.text) }
		} catch (ex: DataIntegrityViolationException) {
			throw duplicate()
		}
	}

	fun list(categoryId: String): GetUserWordsOutDto {
		val userIdx = identity.current().idx!!
		return GetUserWordsOutDto(words.ofUser(categories.get(categoryId).id, userIdx).map { WordOutDto(it.id, it.text) })
	}

	/** 없는 단어나 다른 회원의 단어면 아무것도 하지 않는다. */
	fun delete(wordId: String) = mine.delete(identity.current().idx!!, wordId)

	private fun duplicate() = ServerErrorException(INTERNAL_ERROR_CODE.WORD_ALREADY_EXISTS)

	private companion object {
		const val MAX_LENGTH = 20
	}
}
