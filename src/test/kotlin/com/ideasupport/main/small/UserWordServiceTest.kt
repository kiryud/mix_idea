package com.ideasupport.main.small

import com.ideasupport.core.dto.app.word.AddUserWordInDto
import com.ideasupport.core.entity.*
import com.ideasupport.infra.repository.UserWordRepository
import com.ideasupport.infra.repository.WordRepository
import com.ideasupport.lib.common.component.ContentPolicyComponent
import com.ideasupport.lib.common.component.RequestLimitComponent
import com.ideasupport.lib.common.exception.ServerErrorException
import com.ideasupport.main.app.category.CategoryComponent
import com.ideasupport.main.app.user.UserIdentityComponent
import com.ideasupport.main.app.word.UserWordComponent
import com.ideasupport.main.app.word.UserWordService
import com.ideasupport.main.app.word.WordComponent
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.DynamicTest.dynamicTest
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.TestFactory
import org.mockito.kotlin.*
import org.springframework.dao.DataIntegrityViolationException

class UserWordServiceTest {
	private val words = mock<WordRepository>()
	private val mine = mock<UserWordRepository>()
	private val categories = mock<CategoryComponent>()
	private val identity = mock<UserIdentityComponent>()
	private val limits = mock<RequestLimitComponent>()
	private val policy = ContentPolicyComponent()
	private val component = WordComponent(words, policy)
	private val service = UserWordService(UserWordComponent(words, mine, policy), component, categories, identity, policy, limits)
	private val basic = (1..3).map { WordEntity(id = "w$it", text = "단어$it") }
	private val umbrella = WordEntity(id = "m1", text = "별빛 우산")

	@BeforeEach fun signedInMember() {
		val member = mock<UserEntity>()
		whenever(member.idx).thenReturn(7)
		whenever(identity.current()).thenReturn(member)
		whenever(categories.get("c1")).thenReturn(CategoryEntity(id = "c1", name = "동물"))
		whenever(words.findCategoryWords("c1")).thenReturn(basic)
		whenever(words.saveAndFlush(any<WordEntity>())).thenAnswer { it.arguments[0] }
	}

	private fun add(text: String) = service.add(AddUserWordInDto("c1", text))

	private fun rejected(text: String) = assertThrows(ServerErrorException::class.java) { add(text) }.errorCode

	@Test fun `추가한 단어는 공백을 정리해 로그인한 회원의 단어로 저장한다`() {
		val result = add("  별빛   우산 ")
		assertEquals("별빛 우산", result.text)
		verify(mine).saveAndFlush(argThat<UserWordEntity> { userIdx == 7L && categoryId == "c1" && wordId == result.id })
	}

	@TestFactory fun `빈 단어와 스무 자를 넘는 단어는 거부한다`() =
		listOf(" ", "​", "가".repeat(21)).map { text ->
			dynamicTest("길이 ${text.length}") {
				assertEquals(1100, rejected(text))
				verify(mine, never()).saveAndFlush(any<UserWordEntity>())
			}
		}

	@Test fun `스무 자까지는 추가할 수 있다`() {
		assertEquals(20, add("가".repeat(20)).text.length)
	}

	@TestFactory fun `금지 문구는 띄어쓰기나 보이지 않는 문자를 넣어도 거부한다`() =
		listOf("폭탄 제조", "폭탄제조", "폭탄​제조").map { text ->
			dynamicTest(text.replace("​", "(보이지 않는 문자)")) {
				assertEquals(1106, rejected(text))
				verify(mine, never()).saveAndFlush(any<UserWordEntity>())
			}
		}

	@TestFactory fun `기본 단어나 이미 추가한 내 단어와 같으면 중복으로 거부한다`() =
		listOf("단어1", "단 어 1", "별빛우산").map { text ->
			dynamicTest(text) {
				whenever(words.findUserWords(7, "c1")).thenReturn(listOf(umbrella))
				assertEquals(1112, rejected(text))
			}
		}

	@Test fun `동시에 같은 단어를 추가하면 서버 오류 대신 중복으로 알린다`() {
		whenever(words.saveAndFlush(any<WordEntity>())).thenThrow(DataIntegrityViolationException("duplicate"))
		assertEquals(1112, rejected("별빛 우산"))
	}

	@Test fun `지웠던 단어를 다시 추가하면 남아 있던 단어를 다시 쓴다`() {
		whenever(words.findByTextKey(any())).thenReturn(umbrella)
		assertEquals("m1", add("별빛 우산").id)
		verify(words, never()).saveAndFlush(any<WordEntity>())
	}

	@Test fun `삭제는 로그인한 회원의 단어만 지운다`() {
		val row = UserWordEntity(wordId = "m1", userIdx = 7, categoryId = "c1")
		whenever(mine.findByWordIdAndUserIdx("m1", 7)).thenReturn(row)
		service.delete("m1")
		service.delete("다른 회원의 단어")
		verify(mine, times(1)).delete(any())
		verify(mine).delete(row)
	}

	@Test fun `뽑기 후보는 기본 단어에 내 단어만 더한다`() {
		whenever(words.findUserWords(7, "c1")).thenReturn(listOf(umbrella))
		assertEquals(basic + umbrella, component.forUser("c1", 7))
		assertEquals(basic, component.forUser("c1", 8))
	}

	@Test fun `내 단어로는 아이디어를 만들 수 있지만 다른 회원은 그 단어를 쓸 수 없다`() {
		whenever(words.findUserWords(7, "c1")).thenReturn(listOf(umbrella))
		val ids = listOf("m1", "w1", "w2")
		assertEquals(ids, component.validate("c1", ids, 3, userIdx = 7).map { it.id })
		assertEquals(1100, assertThrows(ServerErrorException::class.java) { component.validate("c1", ids, 3, userIdx = 8) }.errorCode)
	}
}
