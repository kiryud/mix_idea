package com.ideasupport.main.app.word

import com.ideasupport.core.dto.app.word.*
import com.ideasupport.lib.common.annotation.Api
import com.ideasupport.lib.common.annotation.Auths
import com.ideasupport.lib.common.objects.ApiPaths
import io.swagger.v3.oas.annotations.tags.Tag
import jakarta.validation.Valid
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.*

@Tag(name = "CategoryWord", description = "카테고리의 공용 단어와 내 뽑기에서 빼기")
@Auths
@RestController
class CategoryWordController(private val service: CategoryWordService) {
	@Api(path = ApiPaths.CATEGORY_WORDS, summary = "카테고리 단어 목록", description = "공용 단어와 내가 뺐는지를 반환합니다.")
	fun list(
		@RequestParam categoryId: String,
	) = service.list(categoryId)

	@Api(path = ApiPaths.CATEGORY_WORD_EXCLUDED, method = RequestMethod.PUT, summary = "내 뽑기에서 빼기·되살리기", description = "다른 회원의 뽑기는 바뀌지 않습니다.")
	fun setExcluded(
		@PathVariable wordId: String,
		@Valid @RequestBody input: ExcludeWordInDto,
	): ResponseEntity<Void> {
		service.setExcluded(wordId, input)
		return ResponseEntity.noContent().build()
	}
}
