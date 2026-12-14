package com.ideasupport.main.small
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.Assertions.*
import com.ideasupport.lib.common.component.RequestLimitComponent
import com.ideasupport.lib.common.exception.ServerErrorException

class RequestLimitTest {
	@Test fun `회원 한도를 넘으면 재시도 간격을 알려 준다`() {
		val limits = RequestLimitComponent(1, 1, 1, 1)
		limits.check("generation", 1)
		val error = assertThrows(ServerErrorException::class.java) { limits.check("generation", 1) }
		assertEquals(1107, error.errorCode)
		assertTrue(error.retryAfterSeconds!! in 1..60)
	}

	@Test fun `행동별 허용 횟수와 회원별 허용 횟수는 서로 독립이다`() {
		val limits = RequestLimitComponent(1, 1, 1, 1)
		limits.check("generation", 1)
		assertDoesNotThrow {
			limits.check("recipe", 1)
			limits.check("generation", 2)
		}
	}

	@Test fun `공유 IP는 합산 한도가 정해져 있다`() {
		val limits = RequestLimitComponent(1, 1, 1, 1)
		(1L..3L).forEach { limits.check("generation", it) }
		assertThrows(ServerErrorException::class.java) { limits.check("generation", 4) }
	}

	@Test fun `카테고리 생성은 하루 단위 재시도 간격을 쓴다`() {
		val limits = RequestLimitComponent(1, 1, 1, 1)
		limits.check("category", 1)
		val error = assertThrows(ServerErrorException::class.java) { limits.check("category", 1) }
		assertTrue(error.retryAfterSeconds!! in 86395..86400)
	}
}
