package com.ideasupport.main.small

import com.ideasupport.core.dto.app.idea.IdeaOutDto
import com.ideasupport.core.dto.app.saved.SaveIdeaInDto
import com.ideasupport.core.entity.*
import com.ideasupport.infra.repository.SavedIdeaRepository
import com.ideasupport.lib.common.component.ContentPolicyComponent
import com.ideasupport.lib.common.exception.ServerErrorException
import com.ideasupport.main.app.category.CategoryComponent
import com.ideasupport.main.app.guide.*
import com.ideasupport.main.app.idea.IdeaStorageComponent
import com.ideasupport.main.app.saved.SavedIdeaService
import com.ideasupport.main.app.user.UserIdentityComponent
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.DynamicTest.dynamicTest
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.TestFactory
import org.mockito.kotlin.*
import org.springframework.dao.DataIntegrityViolationException
import java.time.Instant

class SavedIdeaServiceTest {
	private val saved = mock<SavedIdeaRepository>()
	private val ideas = mock<IdeaStorageComponent>()
	private val categories = mock<CategoryComponent>()
	private val guides = mock<GuideStorageComponent>()
	private val guideTypes = mock<GuideTypeComponent>()
	private val identity = mock<UserIdentityComponent>()
	private val service = SavedIdeaService(saved, ideas, categories, guides, guideTypes, identity, ContentPolicyComponent())
	private val mine = SavedIdeaEntity(userIdx = 7, ideaId = "i1", tiers = "rare,epic,legend")

	@BeforeEach fun signedInMember() {
		val member = mock<UserEntity>()
		whenever(member.idx).thenReturn(7)
		whenever(identity.current()).thenReturn(member)
		whenever(ideas.get("i1")).thenReturn(IdeaEntity(id = "i1", categoryId = "c1"))
		whenever(ideas.output(any())).thenReturn(IdeaOutDto("i1", "c1", emptyList(), "", "제목", "내용", null, "mock", false, Instant.EPOCH))
		whenever(categories.get("c1")).thenReturn(CategoryEntity(id = "c1", name = "동물"))
		whenever(guideTypes.forCategory("c1")).thenReturn(GuideType.GENERAL)
	}

	@Test fun `처음 저장하면 로그인한 회원의 기록으로 등급과 함께 남는다`() {
		whenever(saved.saveAndFlush(any<SavedIdeaEntity>())).thenAnswer { it.arguments[0] }
		val result = service.save(SaveIdeaInDto("i1", listOf("rare", "epic", "legend")))
		assertTrue(result.created)
		assertEquals("동물", result.saved.categoryName)
		assertEquals(listOf("rare", "epic", "legend"), result.saved.tiers)
		verify(saved).saveAndFlush(argThat<SavedIdeaEntity> { userIdx == 7L && ideaId == "i1" })
	}

	@Test fun `이미 저장한 아이디어는 다시 저장하지 않고 기존 기록을 돌려준다`() {
		whenever(saved.findByUserIdxAndIdeaId(7, "i1")).thenReturn(mine)
		val result = service.save(SaveIdeaInDto("i1"))
		assertFalse(result.created)
		assertEquals(listOf("rare", "epic", "legend"), result.saved.tiers)
		verify(saved, never()).saveAndFlush(any<SavedIdeaEntity>())
	}

	@Test fun `동시에 두 번 저장해도 오류 대신 먼저 저장된 기록을 돌려준다`() {
		whenever(saved.findByUserIdxAndIdeaId(7, "i1")).thenReturn(null, mine)
		whenever(saved.saveAndFlush(any<SavedIdeaEntity>())).thenThrow(DataIntegrityViolationException("duplicate"))
		assertFalse(service.save(SaveIdeaInDto("i1")).created)
	}

	@TestFactory fun `등급은 생략하거나 정해진 값 세 개여야 한다`() =
		listOf(listOf("rare"), listOf("rare", "epic", "gold"), List(4) { "rare" }).map { tiers ->
			dynamicTest(tiers.joinToString()) {
				assertEquals(400, assertThrows(ServerErrorException::class.java) { service.save(SaveIdeaInDto("i1", tiers)) }.httpStatus.value())
				verify(saved, never()).saveAndFlush(any<SavedIdeaEntity>())
			}
		}

	@Test fun `삭제는 로그인한 회원의 기록만 지우고 없는 기록이면 아무것도 하지 않는다`() {
		whenever(saved.findByUserIdxAndIdeaId(7, "i1")).thenReturn(mine)
		service.delete("i1")
		service.delete("missing")
		verify(saved, times(1)).delete(any())
		verify(saved).delete(mine)
	}
}
