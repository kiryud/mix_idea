package com.ideasupport.infra.repository
import com.ideasupport.core.entity.WordEntity
import org.springframework.data.jpa.repository.*
import org.springframework.data.repository.query.Param

interface WordRepository : JpaRepository<WordEntity, String> {
	fun findByTextKey(textKey: String): WordEntity?

	fun findAllByTextKeyIn(textKeys: Collection<String>): List<WordEntity>

	@Query("select w from WordEntity w, CategoryWordEntity cw where cw.wordId = w.id and cw.categoryId = :categoryId order by w.id")
	fun findCategoryWords(
		@Param("categoryId") categoryId: String,
	): List<WordEntity>

	@Query("select w from WordEntity w where exists (select 1 from CategoryWordEntity cw where cw.wordId = w.id)")
	fun findShared(): List<WordEntity>

	@Query(
		"select w from WordEntity w, UserWordEntity u where u.wordId = w.id and u.userIdx = :userIdx and u.categoryId = :categoryId " +
			"order by u.createdAt, w.id",
	)
	fun findUserWords(
		@Param("userIdx") userIdx: Long,
		@Param("categoryId") categoryId: String,
	): List<WordEntity>

	@Query("select e.wordId from ExcludedWordEntity e where e.userIdx = :userIdx and e.categoryId = :categoryId")
	fun findExcludedIds(
		@Param("userIdx") userIdx: Long,
		@Param("categoryId") categoryId: String,
	): List<String>
}
