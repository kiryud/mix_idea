package com.ideasupport.main.large.app.idea

import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test
import org.springframework.dao.DataIntegrityViolationException
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options

class SavedIdeaApiTest : MySqlApiTestSupport() {
	private val path = "/app/saved-ideas"

	private fun idea(
		token: String,
		offset: Int = 0,
	) = request("POST", "/app/ideas", input(offset), token, 201)["idea"]["id"].asText()

	@Test fun `가입하고 로그인한 회원이 저장한 아이디어는 DB에 남고 본인 목록에만 나온다`() {
		val (owner, _) = member()
		val (other, _) = member()
		val id = idea(owner)
		val created = request("POST", path, mapOf("ideaId" to id, "tiers" to listOf("rare", "epic", "legend")), owner, 201)
		assertTrue(created["created"].asBoolean())
		assertFalse(request("POST", path, mapOf("ideaId" to id), owner)["created"].asBoolean())
		assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM saved_ideas WHERE idea_id=?", Int::class.java, id))

		val items = request("GET", path, token = owner)["items"]
		assertEquals(listOf(id), items.map { it["idea"]["id"].asText() })
		assertEquals("음식 개발", items[0]["categoryName"].asText())
		assertEquals(listOf("rare", "epic", "legend"), items[0]["tiers"].map { it.asText() })
		assertTrue(items[0]["guide"].isNull)
		assertTrue(request("GET", path, token = other)["items"].isEmpty)
	}

	@Test fun `최근에 저장한 아이디어가 가이드와 함께 먼저 나오고 숨긴 아이디어는 빠진다`() {
		val (token, _) = member()
		val first = idea(token)
		val second = idea(token, 3)
		request("POST", "/app/ideas/$second/guide", token = token, expected = 201)
		listOf(first, second).forEach { request("POST", path, mapOf("ideaId" to it), token, 201) }
		val items = request("GET", path, token = token)["items"]
		assertEquals(listOf(second, first), items.map { it["idea"]["id"].asText() })
		assertEquals("food", items[0]["guide"]["kind"].asText())
		jdbc.update("UPDATE ideas SET hidden=true WHERE id=?", second)
		assertEquals(listOf(first), request("GET", path, token = token)["items"].map { it["idea"]["id"].asText() })
	}

	@Test fun `삭제하면 내 기록만 지워지고 다른 회원의 기록과 아이디어는 남는다`() {
		val (owner, _) = member()
		val (other, _) = member()
		val id = idea(owner)
		listOf(owner, other).forEach { request("POST", path, mapOf("ideaId" to id), it, 201) }
		repeat(2) { request("DELETE", "$path/$id", token = owner, expected = 204) }
		assertTrue(request("GET", path, token = owner)["items"].isEmpty)
		assertEquals(1, request("GET", path, token = other)["items"].size())
		request("GET", "/app/ideas/$id", token = owner)
	}

	@Test fun `잘못된 저장 요청은 거부되고 웹에서도 삭제를 요청할 수 있다`() {
		val (token, _) = member()
		request("POST", path, mapOf("ideaId" to "missing"), token, 404)
		request("POST", path, mapOf("ideaId" to ""), token, 400)
		request("POST", path, mapOf("ideaId" to idea(token), "tiers" to listOf("rare", "epic", "unknown")), token, 400)
		val preflight = options("$path/x").header("Origin", "http://localhost:3000").header("Access-Control-Request-Method", "DELETE")
		assertEquals(200, mvc.perform(preflight).andReturn().response.status)
	}

	@Test fun `DB는 같은 회원이 같은 아이디어를 두 번 저장하지 못하게 막는다`() {
		val (token, _) = member()
		request("POST", path, mapOf("ideaId" to idea(token)), token, 201)
		assertThrows(DataIntegrityViolationException::class.java) {
			jdbc.update("INSERT INTO saved_ideas (id,user_idx,idea_id,created_at) SELECT UUID(),user_idx,idea_id,created_at FROM saved_ideas")
		}
	}
}
