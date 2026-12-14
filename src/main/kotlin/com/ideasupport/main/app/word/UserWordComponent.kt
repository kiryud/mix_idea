package com.ideasupport.main.app.word

import com.ideasupport.core.entity.UserWordEntity
import com.ideasupport.core.entity.WordEntity
import com.ideasupport.infra.repository.UserWordRepository
import com.ideasupport.infra.repository.WordRepository
import com.ideasupport.lib.common.component.ContentPolicyComponent
import org.springframework.stereotype.Component
import org.springframework.transaction.annotation.Transactional

@Component
class UserWordComponent(
	private val words: WordRepository,
	private val mine: UserWordRepository,
	private val policy: ContentPolicyComponent,
) {
	/** 같은 글자라도 회원·카테고리마다 다른 단어로 저장한다. 지웠던 단어는 아이디어가 쓰고 있을 수 있어 남아 있으므로 다시 쓴다. */
	@Transactional fun save(
		userIdx: Long,
		categoryId: String,
		text: String,
	): WordEntity {
		val key = "user:$userIdx:$categoryId:${policy.key(text)}"
		val word = words.findByTextKey(key) ?: words.saveAndFlush(WordEntity(text = text, textKey = key))
		mine.saveAndFlush(UserWordEntity(wordId = word.id, userIdx = userIdx, categoryId = categoryId))
		return word
	}

	fun delete(
		userIdx: Long,
		wordId: String,
	) {
		mine.findByWordIdAndUserIdx(wordId, userIdx)?.let { mine.delete(it) }
	}
}
