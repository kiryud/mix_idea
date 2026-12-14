package com.ideasupport.main.app.word
import org.springframework.stereotype.Component
import com.ideasupport.core.entity.WordEntity
import com.ideasupport.infra.repository.WordRepository
import com.ideasupport.lib.common.component.ContentPolicyComponent
import com.ideasupport.lib.common.enum.INTERNAL_ERROR_CODE
import com.ideasupport.lib.common.exception.ServerErrorException

@Component
class WordComponent(private val words: WordRepository, private val policy: ContentPolicyComponent) {
	/** 모두가 쓰는 단어. 회원이 직접 추가한 단어는 새 카테고리에 섞이지 않도록 뺀다. */
	fun all(): List<WordEntity> = words.findShared()

	fun inCategory(categoryId: String): List<WordEntity> = words.findCategoryWords(categoryId)

	fun ofUser(
		categoryId: String,
		userIdx: Long,
	): List<WordEntity> = words.findUserWords(userIdx, categoryId)

	/** 이 회원이 뽑을 수 있는 단어: 카테고리의 기본 단어와 본인이 추가한 단어. */
	fun forUser(
		categoryId: String,
		userIdx: Long,
	): List<WordEntity> = inCategory(categoryId) + ofUser(categoryId, userIdx)

	fun validate(
		categoryId: String,
		ids: List<String>,
		required: Int? = null,
		userIdx: Long? = null,
	): List<WordEntity> {
		policy.requireInput(ids.distinct().size == ids.size && (required == null || ids.size == required))
		val found = (if (userIdx == null) inCategory(categoryId) else forUser(categoryId, userIdx)).associateBy { it.id }
		policy.requireInput(ids.all { it in found })
		return ids.map { found.getValue(it) }
	}

	fun draw(
		pool: List<WordEntity>,
		locked: List<WordEntity>,
		previous: List<String>,
	): List<WordEntity> {
		val candidates = pool.filter { candidate -> locked.none { it.id == candidate.id } }
		val needed = 3 - locked.size
		if (candidates.size < needed) throw ServerErrorException(INTERNAL_ERROR_CODE.WORDS_INSUFFICIENT)
		val preferred = candidates.filter { it.id !in previous }.shuffled()
		val rest = candidates.filter { it.id in previous }.shuffled()
		return locked + (preferred + rest).take(needed)
	}
}
