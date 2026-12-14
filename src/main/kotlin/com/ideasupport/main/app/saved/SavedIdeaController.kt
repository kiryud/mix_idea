package com.ideasupport.main.app.saved

import com.ideasupport.core.dto.app.saved.*
import com.ideasupport.lib.common.annotation.*
import com.ideasupport.lib.common.objects.ApiPaths
import io.swagger.v3.oas.annotations.tags.Tag
import jakarta.validation.Valid
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.*

@Tag(name = "SavedIdea", description = "회원별 아이디어 저장 기록")
@Auths
@RestController
class SavedIdeaController(private val service: SavedIdeaService) {
	@Api(path = ApiPaths.SAVED_IDEAS, method = RequestMethod.POST, summary = "아이디어 저장", description = "내 기록에 저장합니다. 이미 저장했으면 기존 기록을 반환합니다.")
	fun save(
		@Valid @RequestBody input: SaveIdeaInDto,
	): ResponseEntity<SaveIdeaOutDto> = service.save(input).let { ResponseEntity.status(if (it.created) 201 else 200).body(it) }

	@Api(path = ApiPaths.SAVED_IDEAS, summary = "내 저장 기록 조회", description = "최근에 저장한 순서로 반환합니다.")
	fun list() = service.list()

	@Api(path = ApiPaths.SAVED_IDEA, method = RequestMethod.DELETE, summary = "저장 기록 삭제", description = "내 기록에서만 지우고 아이디어는 남깁니다.")
	fun delete(
		@PathVariable ideaId: String,
	): ResponseEntity<Void> {
		service.delete(ideaId)
		return ResponseEntity.noContent().build()
	}
}
