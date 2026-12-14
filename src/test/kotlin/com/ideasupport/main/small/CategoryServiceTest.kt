package com.ideasupport.main.small

import com.ideasupport.core.dto.app.category.CategoryNameInDto
import com.ideasupport.core.dto.app.category.CategoryOutDto
import com.ideasupport.core.entity.CategoryEntity
import com.ideasupport.core.entity.UserEntity
import com.ideasupport.core.entity.WordEntity
import com.ideasupport.lib.common.component.ContentPolicyComponent
import com.ideasupport.lib.common.component.GenerationCoordinatorComponent
import com.ideasupport.lib.common.component.RequestLimitComponent
import com.ideasupport.lib.common.enum.INTERNAL_ERROR_CODE
import com.ideasupport.lib.common.exception.ServerErrorException
import com.ideasupport.main.app.category.*
import com.ideasupport.main.app.user.UserIdentityComponent
import com.ideasupport.main.app.word.WordComponent
import com.ideasupport.main.app.word.WordMatchComponent
import com.ideasupport.main.app.word.WordMatchResult
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.mockito.kotlin.*

class CategoryServiceTest {
	private val category = mock<CategoryComponent>()
	private val word = mock<WordComponent>()
	private val match = mock<WordMatchComponent>()
	private val identity = mock<UserIdentityComponent>()
	private val limits = mock<RequestLimitComponent>()
	private val generation = mock<CategoryWordGenerationComponent>()
	private val service =
		CategoryService(category, word, match, identity, ContentPolicyComponent(), limits, generation, GenerationCoordinatorComponent())
	private val linked = listOf(WordEntity(id = "w1", text = "계산기"))
	private val math = CategoryEntity(id = "c1", name = "수학")

	@BeforeEach fun signedInMember() {
		val member = mock<UserEntity>()
		whenever(member.idx).thenReturn(7)
		whenever(identity.current()).thenReturn(member)
		whenever(word.all()).thenReturn(linked)
		whenever(match.match(any(), any(), any(), any())).thenReturn(WordMatchResult(linked, "keyword"))
		whenever(category.output(any())).thenReturn(CategoryOutDto("c1", "수학", "custom", 11, 0, false, "general", "실행 계획"))
	}

	private fun create() = service.create(CategoryNameInDto("수학"))

	@Test fun `새 카테고리는 이어진 기존 단어와 AI가 만든 새 단어를 함께 저장한다`() {
		// given
		val fresh = (1..10).map { "수학$it" }
		whenever(generation.generate("수학", listOf("계산기"))).thenReturn(fresh)
		whenever(category.create(any(), any(), any(), any(), any())).thenReturn(math)

		// when
		val result = create()

		// then
		assertTrue(result.created)
		verify(category).create("수학", linked, fresh, 7, "general")
	}

	@Test fun `AI가 단어를 만들지 못하면 카테고리를 저장하지 않고 이유를 알린다`() {
		// given
		whenever(generation.generate(any(), any())).thenThrow(ServerErrorException(INTERNAL_ERROR_CODE.CATEGORY_MATCH_INSUFFICIENT))

		// when
		val error = assertThrows(ServerErrorException::class.java) { create() }

		// then
		assertEquals(1105, error.errorCode)
		verify(category, never()).create(any(), any(), any(), any(), any())
	}

	@Test fun `이미 있는 카테고리면 AI를 부르지 않고 그대로 돌려준다`() {
		// given
		whenever(category.find("수학")).thenReturn(math)

		// when
		val result = create()

		// then
		assertFalse(result.created)
		verifyNoInteractions(generation)
	}
}
