package com.ideasupport.main.small

import com.ideasupport.core.dto.app.word.ExcludeWordInDto
import com.ideasupport.core.entity.*
import com.ideasupport.infra.repository.ExcludedWordRepository
import com.ideasupport.infra.repository.WordRepository
import com.ideasupport.lib.common.component.ContentPolicyComponent
import com.ideasupport.lib.common.exception.ServerErrorException
import com.ideasupport.main.app.category.CategoryComponent
import com.ideasupport.main.app.user.UserIdentityComponent
import com.ideasupport.main.app.word.CategoryWordService
import com.ideasupport.main.app.word.WordComponent
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.mockito.kotlin.*
import org.springframework.dao.DataIntegrityViolationException

class CategoryWordServiceTest {
	private val words = mock<WordRepository>()
	private val excluded = mock<ExcludedWordRepository>()
	private val categories = mock<CategoryComponent>()
	private val identity = mock<UserIdentityComponent>()
	private val component = WordComponent(words, ContentPolicyComponent())
	private val service = CategoryWordService(component, excluded, categories, identity)
	private val basic = (1..4).map { WordEntity(id = "w$it", text = "단어$it") }
	private val mine = WordEntity(id = "m1", text = "별빛 우산")

	@BeforeEach fun signedInMember() {
		val member = mock<UserEntity>()
		whenever(member.idx).thenReturn(7)
		whenever(identity.current()).thenReturn(member)
		whenever(categories.get("c1")).thenReturn(CategoryEntity(id = "c1", name = "육류"))
		whenever(words.findCategoryWords("c1")).thenReturn(basic)
	}

	private fun set(
		wordId: String,
		value: Boolean,
	) = service.setExcluded(wordId, ExcludeWordInDto("c1", value))

	private fun rejected(wordId: String) = assertThrows(ServerErrorException::class.java) { set(wordId, true) }.errorCode

	@Test fun `뽑기 후보에서 내가 뺀 단어만 빠지고 다른 회원의 후보는 그대로다`() {
		whenever(words.findExcludedIds(7, "c1")).thenReturn(listOf("w2"))
		whenever(words.findUserWords(7, "c1")).thenReturn(listOf(mine))
		assertEquals(listOf("w1", "w3", "w4", "m1"), component.drawable("c1", 7).map { it.id })
		assertEquals(basic, component.drawable("c1", 8))
	}

	@Test fun `목록은 카테고리 단어마다 내가 뺐는지 알려 준다`() {
		whenever(words.findExcludedIds(7, "c1")).thenReturn(listOf("w2"))
		assertEquals(listOf("w2"), service.list("c1").items.filter { it.excluded }.map { it.id })
		assertEquals(4, service.list("c1").items.size)
	}

	@Test fun `단어를 빼면 로그인한 회원의 기록으로 남는다`() {
		set("w1", true)
		verify(excluded).saveAndFlush(argThat<ExcludedWordEntity> { userIdx == 7L && categoryId == "c1" && wordId == "w1" })
	}

	@Test fun `이미 뺀 단어를 또 빼거나 동시에 빼도 오류가 나지 않는다`() {
		whenever(words.findExcludedIds(7, "c1")).thenReturn(listOf("w1"))
		set("w1", true)
		verify(excluded, never()).saveAndFlush(any<ExcludedWordEntity>())

		whenever(words.findExcludedIds(7, "c1")).thenReturn(emptyList())
		whenever(excluded.saveAndFlush(any<ExcludedWordEntity>())).thenThrow(DataIntegrityViolationException("duplicate"))
		assertDoesNotThrow { set("w1", true) }
	}

	@Test fun `뽑을 단어가 세 개만 남으면 더 뺄 수 없다`() {
		whenever(words.findExcludedIds(7, "c1")).thenReturn(listOf("w1"))
		assertEquals(1113, rejected("w2"))
		verify(excluded, never()).saveAndFlush(any<ExcludedWordEntity>())
	}

	@Test fun `이 카테고리의 단어가 아니면 뺄 수 없다`() {
		assertEquals(1100, rejected("다른 카테고리 단어"))
	}

	@Test fun `되살리면 로그인한 회원의 기록만 지운다`() {
		val row = ExcludedWordEntity(userIdx = 7, categoryId = "c1", wordId = "w1")
		whenever(excluded.findByUserIdxAndCategoryIdAndWordId(7, "c1", "w1")).thenReturn(row)
		set("w1", false)
		set("w2", false)
		verify(excluded, times(1)).delete(any())
		verify(excluded).delete(row)
	}
}
