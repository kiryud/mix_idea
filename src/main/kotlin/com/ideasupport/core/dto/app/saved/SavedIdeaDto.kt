package com.ideasupport.core.dto.app.saved

import com.ideasupport.core.dto.app.guide.GuideOutDto
import com.ideasupport.core.dto.app.idea.IdeaOutDto
import jakarta.validation.constraints.NotBlank
import java.time.Instant

data class SaveIdeaInDto(
	@field:NotBlank val ideaId: String,
	val tiers: List<String> = emptyList(),
)

data class SavedIdeaOutDto(val idea: IdeaOutDto, val categoryName: String, val tiers: List<String>, val guide: GuideOutDto?, val savedAt: Instant)

data class SaveIdeaOutDto(val saved: SavedIdeaOutDto, val created: Boolean)

data class GetSavedIdeasOutDto(val items: List<SavedIdeaOutDto>)
