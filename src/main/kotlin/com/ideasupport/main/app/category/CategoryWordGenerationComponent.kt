package com.ideasupport.main.app.category

import com.ideasupport.infra.ai.AiClient
import com.ideasupport.infra.repository.WordRepository
import com.ideasupport.lib.common.component.ContentPolicyComponent
import com.ideasupport.lib.common.enum.INTERNAL_ERROR_CODE
import com.ideasupport.lib.common.exception.ServerErrorException
import org.springframework.stereotype.Component

/** 새 카테고리에 넣을 단어를 AI로 만든다. DB에 없던 단어만 돌려주고 열 개를 못 채우면 실패한다. */
@Component
class CategoryWordGenerationComponent(
	private val ai: AiClient,
	private val words: WordRepository,
	private val policy: ContentPolicyComponent,
) {
	fun generate(
		topic: String,
		related: List<String>,
	): List<String> {
		// 정규화한 키로 중복을 가린다. 값이 null이면 이미 DB에 있는 단어다.
		val seen = linkedMapOf<String, String?>()
		val avoid = related.toMutableList()
		repeat(MAX_ROUNDS) {
			val fresh = ai.generateWords(topic, avoid.toList()).map { policy.normalize(it) }.filter { usable(it) }
			val candidates = fresh.distinctBy { policy.key(it) }.associateBy { policy.key(it) }.filterKeys { it !in seen }
			val existing = if (candidates.isEmpty()) emptySet() else words.findAllByTextKeyIn(candidates.keys).map { it.textKey }.toSet()
			candidates.forEach { (key, text) -> seen[key] = text.takeIf { key !in existing } }
			avoid += candidates.values
			val created = seen.values.filterNotNull()
			if (created.size >= MINIMUM) return created
		}
		throw ServerErrorException(INTERNAL_ERROR_CODE.CATEGORY_MATCH_INSUFFICIENT)
	}

	private fun usable(text: String) = text.isNotBlank() && text.length <= MAX_LENGTH && runCatching { policy.check(text) }.isSuccess

	private companion object {
		const val MINIMUM = 10
		const val MAX_LENGTH = 20
		const val MAX_ROUNDS = 2
	}
}
