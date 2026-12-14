package com.ideasupport.main.app.category
import org.springframework.stereotype.Service
import org.springframework.dao.DataIntegrityViolationException
import com.ideasupport.core.dto.app.category.*
import com.ideasupport.core.dto.app.word.WordOutDto
import com.ideasupport.main.app.user.UserIdentityComponent
import com.ideasupport.main.app.word.WordComponent
import com.ideasupport.main.app.word.WordMatchComponent
import com.ideasupport.lib.common.component.*
import com.ideasupport.main.app.guide.GuideType

@Service
class CategoryService(
	private val category: CategoryComponent,
	private val word: WordComponent,
	private val match: WordMatchComponent,
	private val identity: UserIdentityComponent,
	private val policy: ContentPolicyComponent,
	private val limits: RequestLimitComponent,
	private val generation: CategoryWordGenerationComponent,
	private val coordinator: GenerationCoordinatorComponent,
) {
	fun list(): GetCategoriesOutDto = GetCategoriesOutDto(category.list())

	fun preview(input: CategoryNameInDto): PreviewCategoryOutDto {
		val user = identity.current()
		val name = policy.normalize(input.name)
		policy.requireInput(name.isNotBlank() && name.length <= 50)
		policy.check(name)
		category.find(name)?.let { existing ->
			val candidates = word.inCategory(existing.id)
			return PreviewCategoryOutDto(
				existing.name,
				existing.id,
				false,
				candidates.size,
				candidates.take(10).map {
					WordOutDto(it.id, it.text)
				},
				"cache",
				existing.guideType,
				GuideType.from(existing.guideType).label,
			)
		}
		limits.check("preview", user.idx!!)
		val result = related(name, user.idx!!)
		val type = GuideType.from(input.guideType)
		return PreviewCategoryOutDto(
			name,
			null,
			true,
			result.words.size,
			result.words.take(10).map {
				WordOutDto(it.id, it.text)
			},
			result.source,
			type.value,
			type.label,
		)
	}

	fun create(input: CategoryNameInDto): CreateCategoryOutDto {
		val userIdx = identity.current().idx!!
		val preview = preview(input)
		// 같은 이름을 동시에 만들면 AI를 한 번만 부르고 결과를 함께 쓴다.
		return coordinator.execute("category:${policy.key(preview.name)}") {
			category.find(preview.name)?.let { CreateCategoryOutDto(category.output(it), false) } ?: createNew(preview, userIdx)
		}
	}

	private fun createNew(
		preview: PreviewCategoryOutDto,
		userIdx: Long,
	): CreateCategoryOutDto {
		limits.check("generation", userIdx)
		val linked = related(preview.name, userIdx).words
		val newWords = generation.generate(preview.name, linked.map { it.text })
		limits.check("category", userIdx)
		val save = { CreateCategoryOutDto(category.output(category.create(preview.name, linked, newWords, userIdx, preview.guideType)), true) }
		return try {
			save()
		} catch (ex: DataIntegrityViolationException) {
			// 다른 요청이 같은 카테고리를 먼저 만들었으면 그것을 쓰고, 같은 단어만 먼저 저장했으면 그 단어를 연결해 다시 저장한다.
			category.find(preview.name)?.let { CreateCategoryOutDto(category.output(it), false) } ?: save()
		}
	}

	/** 이름과 글자가 겹치는 기존 단어. 최소 개수를 0으로 두어 AI를 부르지 않는다. */
	private fun related(
		name: String,
		userIdx: Long,
	) = match.match(name, word.all(), 0, userIdx)
}
