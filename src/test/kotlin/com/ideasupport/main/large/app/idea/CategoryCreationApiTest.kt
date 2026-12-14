package com.ideasupport.main.large.app.idea

import com.ideasupport.lib.common.enum.INTERNAL_ERROR_CODE
import com.ideasupport.lib.common.exception.ServerErrorException
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test
import org.mockito.kotlin.*

class CategoryCreationApiTest : MySqlApiTestSupport() {
	private val path = "/app/categories"

	private fun create(
		token: String,
		name: String,
		expected: Int = 201,
	) = request("POST", path, mapOf("name" to name), token, expected)

	@Test fun `기존 단어가 없는 수학 카테고리도 새 단어 열 개 이상으로 만들어지고 바로 뽑고 아이디어를 만들 수 있다`() {
		val (token, _) = member()
		val before = words.count()
		val created = create(token, "수학")["category"]
		val id = created["id"].asText()
		assertTrue(created["wordCount"].asInt() >= 10)
		assertTrue(words.count() - before >= 10)
		assertTrue(words.findCategoryWords(id).size >= 10)

		val drawn = request("POST", "/app/words/draw", mapOf("categoryId" to id), token)["words"].map { it["id"].asText() }
		request("POST", "/app/ideas", mapOf("categoryId" to id, "wordIds" to drawn), token, 201)
	}

	@Test fun `기존 단어와 많이 이어지는 주제에도 새 단어가 열 개 이상 더해진다`() {
		val (token, _) = member()
		val before = words.count()
		val linked = request("POST", "$path/preview", mapOf("name" to "캠핑 요리"), token)["matchedWordCount"].asInt()
		val created = create(token, "캠핑 요리")["category"]
		assertTrue(linked > 0)
		assertTrue(created["wordCount"].asInt() >= linked + 10)
		assertTrue(words.count() - before >= 10)
	}

	@Test fun `AI가 실패하거나 단어가 모자라면 카테고리도 단어도 남지 않고 다시 만들 수 있다`() {
		val (token, _) = member()
		val counts = { listOf(categories.count(), words.count()) }
		val before = counts()
		doThrow(ServerErrorException(INTERNAL_ERROR_CODE.AI_UNAVAILABLE)).whenever(ai).generateWords(any(), any())
		assertEquals(1109, create(token, "수학", 503)["code"].asInt())
		doReturn(listOf("함수", "미분")).whenever(ai).generateWords(any(), any())
		assertEquals(1105, create(token, "수학", 422)["code"].asInt())
		assertEquals(before, counts())

		doCallRealMethod().whenever(ai).generateWords(any(), any())
		create(token, "수학")
	}

	@Test fun `이미 있는 카테고리는 AI를 부르지 않고 그대로 돌려준다`() {
		val (token, _) = member()
		create(token, "수학")
		assertFalse(create(token, "수 학", 200)["created"].asBoolean())
		verify(ai, times(1)).generateWords(any(), any())
	}
}
