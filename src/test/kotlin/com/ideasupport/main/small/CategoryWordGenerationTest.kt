package com.ideasupport.main.small

import com.ideasupport.core.entity.WordEntity
import com.ideasupport.infra.ai.AiClient
import com.ideasupport.infra.ai.MockAiClient
import com.ideasupport.infra.repository.WordRepository
import com.ideasupport.lib.common.component.ContentPolicyComponent
import com.ideasupport.lib.common.enum.INTERNAL_ERROR_CODE
import com.ideasupport.lib.common.exception.ServerErrorException
import com.ideasupport.main.app.category.CategoryWordGenerationComponent
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test
import org.mockito.kotlin.*

class CategoryWordGenerationTest {
	private val ai = mock<AiClient>()
	private val words = mock<WordRepository>()
	private val component = CategoryWordGenerationComponent(ai, words, ContentPolicyComponent())
	private val ten = (1..10).map { "수학$it" }

	private fun answer(vararg replies: List<String>) {
		whenever(ai.generateWords(any(), any())).thenReturn(replies.first(), *replies.drop(1).toTypedArray())
	}

	private fun rejected() = assertThrows(ServerErrorException::class.java) { component.generate("수학", emptyList()) }.errorCode

	@Test fun `새 단어가 열 개면 한 번만 요청하고 모두 돌려준다`() {
		answer(ten)
		assertEquals(ten, component.generate("수학", emptyList()))
		verify(ai, times(1)).generateWords(any(), any())
	}

	@Test fun `빈 단어와 긴 단어와 금지 문구와 중복은 세지 않는다`() {
		answer(ten.take(9) + listOf(" ", "가".repeat(21), "폭탄​제조", "수학 1", "  새   단어 "))
		assertEquals(ten.take(9) + "새 단어", component.generate("수학", emptyList()))
	}

	@Test fun `이미 DB에 있는 단어는 새 단어로 세지 않는다`() {
		whenever(words.findAllByTextKeyIn(any())).thenReturn(listOf(WordEntity(text = "수학1", textKey = "수학1")))
		answer(ten, listOf("함수"))
		assertEquals(ten.drop(1) + "함수", component.generate("수학", emptyList()))
	}

	@Test fun `모자라면 이미 나온 단어를 알려 주며 한 번만 더 요청한다`() {
		answer(ten.take(6), ten.drop(6))
		assertEquals(ten, component.generate("수학", listOf("계산")))
		verify(ai).generateWords("수학", listOf("계산"))
		verify(ai).generateWords("수학", listOf("계산") + ten.take(6))
	}

	@Test fun `두 번 요청해도 열 개가 안 되면 실패로 알린다`() {
		answer(ten.take(5), ten.take(9))
		assertEquals(1105, rejected())
		verify(ai, times(2)).generateWords(any(), any())
	}

	@Test fun `AI가 응답하지 못하면 그 이유를 그대로 알린다`() {
		whenever(ai.generateWords(any(), any())).thenThrow(ServerErrorException(INTERNAL_ERROR_CODE.AI_TIMEOUT))
		assertEquals(1110, rejected())
	}

	@Test fun `시연용 AI도 주제가 길어도 항상 같은 새 단어를 열 개 이상 만든다`() {
		val topic = "아주 긴 이름을 가진 새로운 카테고리 이름".repeat(2)
		val generator = CategoryWordGenerationComponent(MockAiClient(), words, ContentPolicyComponent())
		assertTrue(generator.generate(topic, emptyList()).size >= 10)
		assertEquals(generator.generate(topic, emptyList()), generator.generate(topic, emptyList()))
	}
}
