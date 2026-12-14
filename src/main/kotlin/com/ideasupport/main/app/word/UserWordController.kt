package com.ideasupport.main.app.word

import com.ideasupport.core.dto.app.word.*
import com.ideasupport.lib.common.annotation.Api
import com.ideasupport.lib.common.annotation.Auths
import com.ideasupport.lib.common.objects.ApiPaths
import io.swagger.v3.oas.annotations.tags.Tag
import jakarta.validation.Valid
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.*

@Tag(name = "UserWord", description = "회원이 직접 추가한 단어")
@Auths
@RestController
class UserWordController(private val service: UserWordService) {
	@Api(path = ApiPaths.USER_WORDS, method = RequestMethod.POST, summary = "내 단어 추가", description = "나만 쓰는 단어를 추가합니다. 중복이면 409입니다.")
	fun add(
		@Valid @RequestBody input: AddUserWordInDto,
	): ResponseEntity<WordOutDto> = ResponseEntity.status(201).body(service.add(input))

	@Api(path = ApiPaths.USER_WORDS, summary = "내 단어 목록", description = "카테고리에 내가 추가한 단어를 추가한 순서로 반환합니다.")
	fun list(
		@RequestParam categoryId: String,
	) = service.list(categoryId)

	@Api(path = ApiPaths.USER_WORD, method = RequestMethod.DELETE, summary = "내 단어 삭제", description = "내 뽑기에서 빼고, 이미 만든 아이디어는 남깁니다.")
	fun delete(
		@PathVariable wordId: String,
	): ResponseEntity<Void> {
		service.delete(wordId)
		return ResponseEntity.noContent().build()
	}
}
