package com.ideasupport.main.large.app.idea

import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test

class UserWordApiTest : MySqlApiTestSupport() {
	private val path = "/app/user-words"
	private val category get() = categories.findAll().first { it.name == "음식 개발" }.id

	private fun add(
		token: String,
		text: String = "별빛우산",
		expected: Int = 201,
	) = request("POST", path, mapOf("categoryId" to category, "text" to text), token, expected)

	private fun list(token: String) = request("GET", "$path?categoryId=$category", token = token)["items"].map { it["text"].asText() }

	// 기본 단어 두 개를 고정하고 방향을 내 단어로 주면 남은 한 칸에는 그 단어만 올 수 있다.
	private fun drawMine(
		token: String,
		expected: Int = 200,
	) = request(
		"POST",
		"/app/words/draw",
		mapOf("categoryId" to category, "lockedWordIds" to words.findCategoryWords(category).take(2).map { it.id }, "direction" to "별빛우산"),
		token,
		expected,
	)

	@Test fun `추가한 단어는 내 뽑기와 아이디어에만 쓰이고 다른 회원에게는 나오지 않는다`() {
		val (owner, _) = member()
		val (other, _) = member()
		val id = add(owner)["id"].asText()
		assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM user_words WHERE word_id=?", Int::class.java, id))
		assertEquals(listOf("별빛우산"), list(owner))
		assertTrue(list(other).isEmpty())

		val drawn = drawMine(owner)["words"].map { it["id"].asText() }
		assertEquals(id, drawn.last())
		assertEquals(1103, drawMine(other, 422)["code"].asInt())

		val idea = mapOf("categoryId" to category, "wordIds" to drawn)
		request("POST", "/app/ideas", idea, other, 400)
		val words = request("POST", "/app/ideas", idea, owner, 201)["idea"]["words"].map { it["text"].asText() }
		assertTrue("별빛우산" in words)
	}

	@Test fun `삭제하면 내 뽑기에서 빠지고 만들어 둔 아이디어는 남는다`() {
		val (owner, _) = member()
		val (other, _) = member()
		val id = add(owner)["id"].asText()
		val drawn = drawMine(owner)["words"].map { it["id"].asText() }
		val idea = request("POST", "/app/ideas", mapOf("categoryId" to category, "wordIds" to drawn), owner, 201)["idea"]["id"].asText()

		request("DELETE", "$path/$id", token = other, expected = 204)
		assertEquals(listOf("별빛우산"), list(owner))
		repeat(2) { request("DELETE", "$path/$id", token = owner, expected = 204) }
		assertTrue(list(owner).isEmpty())
		drawMine(owner, 422)
		assertTrue("별빛우산" in request("GET", "/app/ideas/$idea", token = owner)["idea"]["words"].map { it["text"].asText() })
		assertEquals(id, add(owner)["id"].asText())
	}

	@Test fun `같은 단어를 두 회원이 각자 추가할 수 있고 한 회원이 두 번 추가할 수는 없다`() {
		val (owner, _) = member()
		val (other, _) = member()
		assertNotEquals(add(owner)["id"].asText(), add(other)["id"].asText())
		assertEquals(1112, add(owner, "별빛 우산", 409)["code"].asInt())
		assertEquals(1112, add(owner, "감자", 409)["code"].asInt())
	}

	@Test fun `내 단어는 다른 회원이 만드는 새 카테고리에 섞이지 않는다`() {
		val (owner, _) = member()
		val (other, _) = member()
		// 마지막 단어는 시연용 AI가 만드는 단어와 글자가 같다.
		val mine = ((0..9).map { "별빛우산$it" } + "별빛우산 기초").map { add(owner, it)["id"].asText() }
		val created = request("POST", "/app/categories", mapOf("name" to "별빛우산"), other, 201)["category"]["id"].asText()

		val linked = words.findCategoryWords(created)
		assertTrue(linked.size >= 10)
		assertTrue(linked.none { it.id in mine })
		assertEquals(mine.size, list(owner).size)
	}

	@Test fun `로그인하지 않았거나 잘못된 단어와 카테고리는 거부한다`() {
		val (token, _) = member()
		val body = mapOf("categoryId" to category, "text" to "별빛우산")
		request("POST", path, body, expected = 401)
		request("GET", "$path?categoryId=$category", expected = 401)
		request("DELETE", "$path/x", expected = 401)
		add(token, " ", 400)
		add(token, "가".repeat(21), 400)
		add(token, "폭탄​제조", 422)
		request("POST", path, body + ("categoryId" to "missing"), token, 404)
		request("GET", "$path?categoryId=missing", token = token, expected = 404)
	}
}
