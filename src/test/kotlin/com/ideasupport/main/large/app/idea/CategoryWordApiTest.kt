package com.ideasupport.main.large.app.idea

import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test
import java.util.UUID

class CategoryWordApiTest : MySqlApiTestSupport() {
	private val path = "/app/category-words"

	private fun newCategory(token: String) =
		request("POST", "/app/categories", mapOf("name" to "캠핑 요리 ${UUID.randomUUID()}"), token, 201)["category"]["id"].asText()

	private fun list(
		token: String,
		category: String,
	) = request("GET", "$path?categoryId=$category", token = token)["items"].associate { it["id"].asText() to it["excluded"].asBoolean() }

	private fun exclude(
		token: String,
		category: String,
		word: String,
		value: Boolean = true,
		expected: Int = 204,
	) = request("PUT", "$path/$word/excluded", mapOf("categoryId" to category, "excluded" to value), token, expected)

	private fun draw(
		token: String,
		category: String,
		locked: List<String> = emptyList(),
		previous: List<String> = emptyList(),
		expected: Int = 200,
	) = request(
		"POST",
		"/app/words/draw",
		mapOf("categoryId" to category, "lockedWordIds" to locked, "previousWordIds" to previous),
		token,
		expected,
	)

	private fun drawnIds(
		token: String,
		category: String,
		locked: List<String> = emptyList(),
		previous: List<String> = emptyList(),
	) = draw(token, category, locked, previous)["words"].map { it["id"].asText() }

	@Test fun `뺀 단어는 내 뽑기에만 안 나오고 되살리면 다시 나온다`() {
		val (owner, _) = member()
		val (other, _) = member()
		val category = newCategory(owner)
		val all = list(owner, category).keys.toList()
		val left = all.take(3)
		all.drop(3).forEach { exclude(owner, category, it) }
		assertEquals(left.toSet(), list(owner, category).filterValues { !it }.keys)
		assertEquals(left.toSet(), drawnIds(owner, category).toSet())

		// 다른 회원은 직전 단어가 아닌 단어부터 뽑으므로 내가 뺀 단어가 나온다.
		assertTrue(list(other, category).values.none { it })
		assertTrue(drawnIds(other, category, previous = left).none { it in left })

		exclude(owner, category, all.last(), false)
		assertEquals(all.last(), drawnIds(owner, category, left.take(2), listOf(left[2])).last())
	}

	@Test fun `뽑을 단어가 세 개보다 적어지면 빼기와 뽑기가 이유를 알린다`() {
		val (token, _) = member()
		val category = newCategory(token)
		val mine = request("POST", "/app/user-words", mapOf("categoryId" to category, "text" to "별빛우산"), token, 201)["id"].asText()
		val all = list(token, category).keys.toList()
		all.drop(2).forEach { exclude(token, category, it) }
		assertEquals(1113, exclude(token, category, all[0], expected = 422)["code"].asInt())
		request("DELETE", "/app/user-words/$mine", token = token, expected = 204)
		assertEquals(1104, draw(token, category, expected = 422)["code"].asInt())
	}

	@Test fun `화면에 뽑혀 있던 단어를 빼도 다시 뽑기와 아이디어 만들기는 된다`() {
		val (token, _) = member()
		val category = newCategory(token)
		val drawn = drawnIds(token, category)
		repeat(2) { exclude(token, category, drawn[0]) }
		assertFalse(drawn[0] in drawnIds(token, category, previous = drawn))
		request("POST", "/app/ideas", mapOf("categoryId" to category, "wordIds" to drawn), token, 201)
	}

	@Test fun `로그인하지 않았거나 카테고리에 없는 단어면 거부한다`() {
		val (token, _) = member()
		val category = newCategory(token)
		request("GET", "$path?categoryId=$category", expected = 401)
		request("PUT", "$path/x/excluded", mapOf("categoryId" to category, "excluded" to true), expected = 401)
		request("GET", "$path?categoryId=missing", token = token, expected = 404)
		exclude(token, "missing", "x", expected = 404)
		exclude(token, category, "x", expected = 400)
	}
}
