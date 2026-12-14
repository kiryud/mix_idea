package com.ideasupport.main.large.app.idea

import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options

class SavedIdeaApiTest : MySqlApiTestSupport() {
	private val path = "/app/saved-ideas"

	private fun idea(
		token: String,
		offset: Int = 0,
	) = request("POST", "/app/ideas", input(offset), token, 201)["idea"]["id"].asText()

	@Test fun `saved idea is stored in the database and listed for its owner only`() {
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

	@Test fun `latest saved idea comes first with its guide and hidden ideas are excluded`() {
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

	@Test fun `delete removes only my record and keeps the idea`() {
		val (owner, _) = member()
		val (other, _) = member()
		val id = idea(owner)
		listOf(owner, other).forEach { request("POST", path, mapOf("ideaId" to id), it, 201) }
		repeat(2) { request("DELETE", "$path/$id", token = owner, expected = 204) }
		assertTrue(request("GET", path, token = owner)["items"].isEmpty)
		assertEquals(1, request("GET", path, token = other)["items"].size())
		request("GET", "/app/ideas/$id", token = owner)
	}

	@Test fun `invalid input is rejected and web clients may delete`() {
		val (token, _) = member()
		request("POST", path, mapOf("ideaId" to "missing"), token, 404)
		request("POST", path, mapOf("ideaId" to ""), token, 400)
		request("POST", path, mapOf("ideaId" to idea(token), "tiers" to listOf("rare", "epic", "unknown")), token, 400)
		val preflight = options("$path/x").header("Origin", "http://localhost:3000").header("Access-Control-Request-Method", "DELETE")
		assertEquals(200, mvc.perform(preflight).andReturn().response.status)
	}
}
