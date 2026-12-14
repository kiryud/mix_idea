package com.ideasupport.main.small

import ch.qos.logback.classic.Level
import ch.qos.logback.classic.Logger
import ch.qos.logback.classic.spi.ILoggingEvent
import ch.qos.logback.core.read.ListAppender
import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import com.ideasupport.infra.ai.GeminiAiClient
import com.ideasupport.infra.ai.GeminiHttpComponent
import com.ideasupport.lib.common.exception.ServerErrorException
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.DynamicTest.dynamicTest
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.TestFactory
import org.mockito.kotlin.any
import org.mockito.Mockito.*
import org.slf4j.LoggerFactory
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.net.http.HttpTimeoutException
import java.io.IOException

class GeminiAiClientTest {
	@TestFactory fun `유형별 가이드는 실제 호출 없이 Gemini 전송 계층으로 해석된다`() =
		listOf("software", "contest", "general").map { kind ->
			dynamicTest(kind) {
				respond(
					body =
						envelope(
							"""{"kind":"$kind","feasible":true,"summary":"분야별 가이드","requirements":[{"name":"준비","detail":"자료"}],"steps":[{"order":1,"title":"검증","description":"작게 시작합니다"}]}""",
						),
				)
				val result = client().generateGuide("카테고리", "아이디어 제목", "구체적인 아이디어", kind)
				assertEquals(kind, result.kind)
				assertEquals("자료", result.requirements.first().detail)
			}
		}

	@Test fun `지원하지 않는 가이드 유형은 제공자를 호출하지 않는다`() {
		assertThrows(ServerErrorException::class.java) { client().generateGuide("분야", "제목", "설명", "unknown") }
		verifyNoInteractions(transport)
	}

	private val mapper = jacksonObjectMapper()
	private val transport = mock(GeminiHttpComponent::class.java)

	private fun client(
		key: String = "test-only-key",
		model: String = "test-model",
		ideaTimeout: Long = 5,
	) = GeminiAiClient(
		mapper,
		key,
		model,
		ideaTimeout,
		20,
		15,
		1,
		transport,
	)

	private fun respond(
		status: Int = 200,
		body: String,
	) {
		val response = response(status, body)
		`when`(transport.send(any())).thenReturn(response)
	}

	private fun response(
		status: Int,
		body: String,
	): HttpResponse<String> {
		@Suppress("UNCHECKED_CAST")
		val response = mock(HttpResponse::class.java) as HttpResponse<String>
		`when`(response.statusCode()).thenReturn(status)
		`when`(response.body()).thenReturn(body)
		return response
	}

	private fun envelope(text: String) =
		mapper.writeValueAsString(
			mapOf("candidates" to listOf(mapOf("finishReason" to "STOP", "content" to mapOf("parts" to listOf(mapOf("text" to text)))))),
		)

	private fun generate(api: GeminiAiClient = client()) = api.generateIdea("음식", listOf("감자", "치즈", "캠핑"), "간편", null)

	@Test fun `올바른 구조의 응답은 해석된다`() {
		respond(body = envelope("""{"title":"제목","content":"설명"}"""))
		assertEquals("제목", generate().title)
	}

	@TestFactory fun `제공자 HTTP 오류는 고정된 도메인 오류로 변환된다`() =
		listOf(429 to 1107, 401 to 1109, 500 to 1109).map { (status, error) ->
			dynamicTest("HTTP $status") {
				respond(status, "private upstream error")
				assertEquals(error, assertThrows(ServerErrorException::class.java) { generate() }.errorCode)
			}
		}

	@TestFactory fun `잘못된 응답 껍데기는 거부된다`() =
		listOf(
			"no candidates" to "{}",
			"non STOP" to """{"candidates":[{"finishReason":"MAX_TOKENS"}]}""",
			"blank content" to envelope(""),
			"oversized content" to envelope("a".repeat(50001)),
			"invalid inner JSON" to envelope("not-json"),
			"missing required fields" to envelope("{}"),
		).map { (name, body) ->
			dynamicTest(name) {
				respond(body = body)
				assertEquals(1108, assertThrows(ServerErrorException::class.java) { generate() }.errorCode)
			}
		}

	@Test fun `시간 초과는 504 도메인 오류이며 재시도를 위해 허가를 반납한다`() {
		`when`(transport.send(any())).thenAnswer { throw HttpTimeoutException("timeout") }
		val api = client()
		assertEquals(1110, assertThrows(ServerErrorException::class.java) { generate(api) }.errorCode)
		respond(body = envelope("""{"title":"회복","content":"성공"}"""))
		assertEquals("회복", generate(api).title)
	}

	@Test fun `네트워크 실패는 제공자 세부 정보를 숨긴다`() {
		`when`(transport.send(any())).thenAnswer { throw IOException("private upstream data") }
		val error = assertThrows(ServerErrorException::class.java) { generate() }
		assertEquals(1109, error.errorCode)
		assertFalse(error.message!!.contains("private"))
	}

	@Test fun `인증 정보가 없거나 모델이 잘못되면 제공자에 연락하지 않는다`() {
		assertThrows(ServerErrorException::class.java) { generate(client(key = "")) }
		assertThrows(ServerErrorException::class.java) { generate(client(model = "../bad")) }
		verifyNoInteractions(transport)
	}

	@Test fun `생각 부분은 구조화된 출력에서 제외된다`() {
		respond(
			body = """{"candidates":[{"finishReason":"STOP","content":{"parts":[{"thought":true,"text":"hidden reasoning"},{"text":"{\"title\":\"제목\",\"content\":\"설명\"}"}]}}]}""",
		)
		assertEquals("제목", generate().title)
	}

	@Test fun `단어 매칭은 문자열 배열을 요구한다`() {
		respond(body = envelope("""{"wordIds":[123]}"""))
		assertEquals(1108, assertThrows(ServerErrorException::class.java) { client().selectWords("주제", emptyList()) }.errorCode)
	}

	@Test fun `단어 매칭은 이후 후보 검증을 위해 아이디를 반환한다`() {
		respond(body = envelope("""{"wordIds":["w1","w2"]}"""))
		assertEquals(listOf("w1", "w2"), client().selectWords("주제", emptyList()))
	}

	@TestFactory fun `일시적인 HTTP 오류는 한 번 다시 시도해 복구할 수 있다`() =
		listOf(429, 500, 502, 503, 504).map { status ->
			dynamicTest("HTTP $status") {
				reset(transport)
				val failed = response(status, "{}")
				val recovered = response(200, envelope("""{"title":"회복","content":"성공"}"""))
				`when`(transport.send(any())).thenReturn(failed, recovered)
				assertEquals("회복", generate().title)
				verify(transport, times(2)).send(any())
			}
		}

	@Test fun `네트워크 실패는 한 번 다시 시도해 복구할 수 있다`() {
		val recovered = response(200, envelope("""{"title":"회복","content":"성공"}"""))
		`when`(transport.send(any())).thenAnswer { throw IOException("reset") }.thenReturn(recovered)
		assertEquals("회복", generate().title)
		verify(transport, times(2)).send(any())
	}

	@Test fun `일시 오류가 이어지면 두 번 만에 멈춘다`() {
		respond(503, "{}")
		assertEquals(1109, assertThrows(ServerErrorException::class.java) { generate() }.errorCode)
		verify(transport, times(2)).send(any())
	}

	@TestFactory fun `다시 해도 소용없는 HTTP 오류는 재시도하지 않는다`() =
		listOf(400, 401, 403, 404).map { status ->
			dynamicTest("HTTP $status") {
				reset(transport)
				respond(status, "{}")
				assertEquals(1109, assertThrows(ServerErrorException::class.java) { generate() }.errorCode)
				verify(transport, times(1)).send(any())
			}
		}

	@Test fun `남은 시간이 너무 적으면 일시 오류도 재시도하지 않는다`() {
		respond(503, "{}")
		assertEquals(1109, assertThrows(ServerErrorException::class.java) { generate(client(ideaTimeout = 1)) }.errorCode)
		verify(transport, times(1)).send(any())
	}

	@Test fun `재시도는 첫 시도에서 남은 시간만 쓴다`() {
		val timeouts = mutableListOf<Long>()
		val failed = response(503, "{}")
		`when`(transport.send(any())).thenAnswer {
			timeouts += it.getArgument<HttpRequest>(0).timeout().get().toMillis()
			failed
		}
		assertThrows(ServerErrorException::class.java) { generate() }
		assertEquals(2, timeouts.size)
		assertTrue(timeouts[0] <= 5000)
		assertTrue(timeouts[1] <= 4750)
	}

	@Test fun `실패 로그에는 제공자 원인만 남고 API 키는 남지 않는다`() {
		val logger = LoggerFactory.getLogger(GeminiAiClient::class.java) as Logger
		val appender = ListAppender<ILoggingEvent>().apply { start() }
		logger.addAppender(appender)
		try {
			respond(503, """{"error":{"status":"UNAVAILABLE","message":"overloaded test-only-key AIzaFakeKey_123"}}""")
			assertThrows(ServerErrorException::class.java) { generate() }
		} finally {
			logger.detachAppender(appender)
		}
		val messages = appender.list.map { it.formattedMessage }
		assertEquals(2, messages.size)
		assertTrue(appender.list.all { it.level == Level.WARN })
		assertTrue(messages[0].contains("http=503 status=UNAVAILABLE message=overloaded"))
		assertTrue(messages[0].contains("attempt=1/2") && messages[0].contains("retry=true"))
		assertTrue(messages[1].contains("attempt=2/2") && messages[1].contains("retry=false"))
		assertFalse(messages.any { it.contains("test-only-key") || it.contains("AIza") })
	}

	@Test fun `주제에 맞는 새 단어 목록을 해석하고 피할 단어를 함께 보낸다`() {
		respond(body = envelope("""{"words":["함수","미분"]}"""))
		assertEquals(listOf("함수", "미분"), client().generateWords("수학", listOf("계산")))
	}

	@TestFactory fun `단어 목록 형식이 잘못되면 AI 응답 오류로 처리한다`() =
		listOf("""{"words":"함수"}""", """{"words":[1]}""", """{}""", "not-json").map { text ->
			dynamicTest(text) {
				respond(body = envelope(text))
				assertEquals(1108, assertThrows(ServerErrorException::class.java) { client().generateWords("수학", emptyList()) }.errorCode)
			}
		}
}
