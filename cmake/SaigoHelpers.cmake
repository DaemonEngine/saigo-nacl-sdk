macro(FindTool SLUG FILE NAME ENABLEMENT)
	set("DEFAULT_${SLUG}" "${ENABLEMENT}")

	find_program(PATH_${SLUG} NAMES "${FILE}")

	if (NOT PATH_${SLUG})
		set("DEFAULT_${SLUG}" OFF)
	endif()

	option("USE_${SLUG}" "Enable ${NAME} when possible." "${DEFAULT_${SLUG}}")

	if (PATH_${SLUG})
		if (USE_${SLUG})
			message(STATUS "${NAME} available and used")
		else()
			message(STATUS "${NAME} available but not used")
		endif()
	else()
		message(STATUS "${NAME} not available")
	endif()
endmacro()

macro(ListToString NAME)
	list(JOIN ${NAME} " " ${NAME}_STRING)
endmacro()

function(GetSlugFromTarget NAME SLUG_NAME)
	string(TOUPPER "${NAME}" SLUG)
	string(REPLACE "-" "_" SLUG "${SLUG}")
	set("${SLUG_NAME}" "${SLUG}" PARENT_SCOPE)
endfunction()

function(AddBuildTargetOption NAME)
	GetSlugFromTarget("${NAME}" "SLUG")

	if (NOT CLONE_SHARED_REPOSITORIES)
		option(BUILD_${SLUG} "Build the ${NAME}." ON)

		if (BUILD_${SLUG})
			if (NOT TARGET "${NAME}")
				add_custom_target("${NAME}" ALL)
			endif()
		endif()
	endif()
endfunction()

macro(AddGitProject NAME DIR URL TAG)
	GetSlugFromTarget("${NAME}" "SLUG")

	set(GIT_REPOSITORY_${SLUG} "${URL}" CACHE STRING "${NAME} git repository location.")
	mark_as_advanced(GIT_REPOSITORY_${SLUG})

	set(REPOSITORY_DIR_${SLUG} "${DIR}")
	set(REPOSITORY_TAG_${SLUG} "${TAG}")

	AddBuildTargetOption("${NAME}")

	set(patch_list "${ARGN}")

	if (patch_list)
		list(APPEND PATCH_${SLUG}
			git reset --hard "${REPOSITORY_TAG_${SLUG}}")

		foreach(patch_file IN LISTS patch_list)
			string(FIND "${patch_file}" "/" POS)

			if (POS EQUAL -1)
				list(APPEND PATCH_${SLUG}
					&& git -c user.name=saigo-nacl-sdk -c user.email=saigo-nacl-sdk
						am --committer-date-is-author-date "${PATCHES_DIR}/${DIR}/${patch_file}")
			else()
				list(APPEND PATCH_${SLUG}
					&& git -c user.name=saigo-nacl-sdk -c user.email=saigo-nacl-sdk
						am --committer-date-is-author-date "${PATCHES_DIR}/${patch_file}")
			endif()
		endforeach()
	else()
		set(PATCH_${SLUG} echo)
	endif()

	if (CLONE_SHARED_REPOSITORIES)
		option(CLONE_${SLUG} "Clone the ${NAME} repository." ON)

		if (CLONE_${SLUG})
			ExternalProject_Add("${REPOSITORY_DIR_${SLUG}}-shared-repository"
				SOURCE_DIR "${DIR}"
				GIT_REPOSITORY "${GIT_REPOSITORY_${SLUG}}"
				GIT_TAG "${TAG}"
				PATCH_COMMAND "${PATCH_${SLUG}}"
				CONFIGURE_COMMAND echo
				BUILD_COMMAND echo
				INSTALL_COMMAND echo
			)
		endif()
	elseif (SHARED_REPOSITORIES_DIR)
		set(SOURCE_DIR_${SLUG} "${SHARED_REPOSITORIES_DIR}/${DIR}")

		set(EP_OPTIONS_${SLUG}
			SOURCE_DIR "${SOURCE_DIR_${SLUG}}"
		)
	else()
		set(EP_SOURCE_DIR_${SLUG} "${EXTERNAL_PROJECT_SOURCES_DIR}/${DIR}")
		set(SOURCE_DIR_${SLUG} "${CMAKE_BINARY_DIR}/${EP_SOURCE_DIR_${SLUG}}")
		set(REPOSITORY_${SLUG} "${GIT_REPOSITORY_${SLUG}}")

		if (${BUILD_${SLUG}})
			# Project to just check out the code and patch it because CMake's implementation sucks.
			# An external project *build* step has the desired semantics that success
			# is cached until you change the instructions. Unlike the update step
			# that either runs every time, or (if you set UPDATE_DISCONNECTED) refuses
			# to fetch changes.
			# If you need to force a resync, rm -r ExternalProjects/Stamp/${NAME}-sync
			ExternalProject_Add(${NAME}-sync
				DOWNLOAD_COMMAND echo
				BINARY_DIR "${EP_SOURCE_DIR_${SLUG}}"
				CONFIGURE_COMMAND echo
				INSTALL_COMMAND echo
				BUILD_COMMAND
					# Avoid cloning full history but keep last 20 commits for a bit of context
					sh -c "test -e .git || git clone --depth 20 -- '${GIT_REPOSITORY_${SLUG}}' ."
					&& sh -c "git rev-parse --verify --quiet -- '${TAG}' || git fetch origin -- '${TAG}'"
					# Checkout or patch should fail if there are conflicting uncommitted changes.
					&& git checkout "${TAG}"
					&& ${PATCH_${SLUG}}
			)
		endif()

		set(EP_OPTIONS_${SLUG}
			SOURCE_DIR "${EP_SOURCE_DIR_${SLUG}}"
			DOWNLOAD_COMMAND echo
			DEPENDS ${NAME}-sync
		)
	endif()
endmacro()

macro(AddTarProject PARENT_NAME NAME SUBDIR URL)
	GetSlugFromTarget("${PARENT_NAME}" "PARENT_SLUG")

	AddBuildTargetOption("${PARENT_NAME}")

	set(TARGET_NAME "${PARENT_NAME}-${NAME}")
	GetSlugFromTarget("${TARGET_NAME}" "TARGET_SLUG")

	AddBuildTargetOption("${TARGET_NAME}")

	set(DIR "${TARGET_NAME}")
	set(SUBDIR_${TARGET_SLUG} "${SUBDIR}")

	set(TARBALL_${TARGET_SLUG} ${URL} CACHE STRING "${TARGET_NAME} repository.")
	mark_as_advanced(TARBALL_${TARGET_SLUG})

	if (SHARED_REPOSITORIES_DIR)
		set(SOURCE_DIR_${TARGET_SLUG} "${SHARED_REPOSITORIES_DIR}/${DIR}")
	else()
		set(SOURCE_DIR_${TARGET_SLUG} "${EXTERNAL_PROJECT_SOURCES_DIR}/${DIR}")
	endif()

	if (CLONE_SHARED_REPOSITORIES)
		option(CLONE_${TARGET_SLUG} "Clone the ${TARGET_NAME}." ON)

		if (CLONE_${TARGET_SLUG})
			ExternalProject_Add("${TARGET_NAME}-directory"
				URL "${URL}"
				SOURCE_DIR "${SOURCE_DIR_${TARGET_SLUG}}"
				CONFIGURE_COMMAND echo
				BUILD_COMMAND echo
				INSTALL_COMMAND echo
				DOWNLOAD_EXTRACT_TIMESTAMP ON
			)
		endif()
	endif()

	if (SHARED_REPOSITORIES_DIR)
		set(SOURCE_DIR_${TARGET_SLUG} ${SHARED_REPOSITORIES_DIR}/${DIR})

		set(EP_OPTIONS_${TARGET_SLUG}
			SOURCE_DIR "${SOURCE_DIR_${TARGET_SLUG}}"
		)
	else()
		set(EP_SOURCE_DIR_${TARGET_SLUG} ${EXTERNAL_PROJECT_SOURCES_DIR}/${DIR})
		set(SOURCE_DIR_${TARGET_SLUG} "${CMAKE_BINARY_DIR}/${EP_SOURCE_DIR_${TARGET_SLUG}}")

		set(EP_OPTIONS_${TARGET_SLUG}
			SOURCE_DIR "${EP_SOURCE_DIR_${TARGET_SLUG}}"
			URL "${URL}"
		)
	endif()

	if (BUILD_${PARENT_SLUG} AND BUILD_${TARGET_SLUG})
		ExternalProject_Add("${TARGET_NAME}-binaries"
			${EP_OPTIONS_${TARGET_SLUG}}
			CONFIGURE_COMMAND echo
			BUILD_COMMAND echo
			INSTALL_COMMAND
				${CMAKE_COMMAND} -E make_directory
					"${CMAKE_INSTALL_PREFIX}/${SUBDIR_${TARGET_SLUG}}"
			COMMAND
				${CMAKE_COMMAND} -E copy_directory
					"${SOURCE_DIR_${TARGET_SLUG}}"
					"${CMAKE_INSTALL_PREFIX}/${SUBDIR_${TARGET_SLUG}}"
			DOWNLOAD_EXTRACT_TIMESTAMP ON
		)

		add_dependencies(${PARENT_NAME} ${TARGET_NAME}-binaries)
	endif()
endmacro()

function(PrefixBinaryNames targetName toolNames systemName)
	set(renamesName ${targetName}-${systemName}-${targetName}-renames)
	add_custom_target(${renamesName} ALL)
	add_dependencies(${targetName} ${renamesName})
	add_dependencies(${renamesName} ${targetName}-binaries)

	foreach(toolName ${toolNames})
		set(oldPath "${toolName}${CMAKE_EXECUTABLE_SUFFIX}")
		set(newFile "${systemName}-${toolName}")
		set(newPath "${newFile}${CMAKE_EXECUTABLE_SUFFIX}")
		set(renameName "${targetName}-${newFile}")

		add_custom_target(${renameName}
			COMMAND
				${CMAKE_COMMAND}
					"-DOLD_FILE=${CMAKE_INSTALL_PREFIX}/bin/${oldPath}"
					"-DNEW_FILE=${CMAKE_INSTALL_PREFIX}/bin/${newPath}"
					-P "${CMAKE_SOURCE_DIR}/cmake/SaigoRenameWhenNeeded.cmake"
			DEPENDS ${targetName}-binaries
			VERBATIM
		)

		add_dependencies(${renamesName} ${renameName})
	endforeach()
endfunction()

function(AddPrefixBinaryAliases targetName referenceName toolNames systemName)
	set(renamesName ${targetName}-${targetPrefix}${targetName}-aliases)
	add_custom_target(${renamesName} ALL)
	add_dependencies(${targetName} ${renamesName})
	add_dependencies(${renamesName} ${targetName}-binaries)

	foreach(toolName ${toolNames})
		set(referencePath "${systemName}-${referenceName}${CMAKE_EXECUTABLE_SUFFIX}")
		set(aliasFile "${systemName}-${toolName}")
		set(aliasName "${targetName}-${aliasFile}")
		set(aliasPath "${CMAKE_INSTALL_PREFIX}/bin/${aliasFile}${CMAKE_EXECUTABLE_SUFFIX}")

		add_custom_target(${aliasName}
			ALL
			COMMAND
				${CMAKE_COMMAND} -E remove
					"${aliasPath}"
			COMMAND
				${CMAKE_COMMAND} -E create_symlink
					"${referencePath}" "${aliasPath}"
			DEPENDS ${targetName}-binaries
		)

		add_dependencies(${targetName} ${aliasName})
	endforeach()
endfunction()

function(AddBinaryAliases targetName toolNames systemName archNames)
	set(aliasesName ${targetName}-aliases)
	add_custom_target(${aliasesName} ALL)
	add_dependencies(${targetName} ${aliasesName})
	add_dependencies(${aliasesName} ${targetName}-binaries)

	foreach(archName ${archNames})
		foreach(toolName ${toolNames})
			set(referencePath "${systemName}-${toolName}${CMAKE_EXECUTABLE_SUFFIX}")
			set(aliasFile "${archName}-${systemName}-${toolName}")
			set(aliasPath "${CMAKE_INSTALL_PREFIX}/bin/${aliasFile}${CMAKE_EXECUTABLE_SUFFIX}")
			set(aliasName "${targetName}-${aliasFile}")

			add_custom_target(${aliasName}
				ALL
				COMMAND
					${CMAKE_COMMAND} -E remove
						"${aliasPath}"
				COMMAND
					${CMAKE_COMMAND} -E create_symlink
						"${referencePath}" "${aliasPath}"
				DEPENDS ${targetName}-binaries
			)

			add_dependencies(${aliasesName} ${aliasName})
		endforeach()
	endforeach()
endfunction()

function(AddDirectoryBinaryAliases targetName toolNames systemName primaryArchName)
	set(aliasesName ${targetName}-directory-binary-aliases)
	add_custom_target(${aliasesName} ALL)
	add_dependencies(${targetName} ${aliasesName})
	add_dependencies(${aliasesName} ${targetName}-binaries)

	set(referenceName "${primaryArchName}-${systemName}")

	foreach(toolName ${toolNames})
		set(toolDirPath "${CMAKE_INSTALL_PREFIX}/${referenceName}/bin")
		set(toolPath "${toolDirPath}/${toolName}${CMAKE_EXECUTABLE_SUFFIX}")
		set(referencePath "../../bin/${referenceName}-${toolName}${CMAKE_EXECUTABLE_SUFFIX}")

		add_custom_target(${targetName}-${toolName}-alias
			ALL
			COMMAND
				${CMAKE_COMMAND} -E make_directory
					"${toolDirPath}"
			COMMAND
				${CMAKE_COMMAND} -E remove
					"${toolPath}"
			COMMAND
				${CMAKE_COMMAND} -E create_symlink
					"${referencePath}" "${toolPath}"
			DEPENDS ${targetName}-binaries
		)

		add_dependencies(${aliasesName} ${targetName}-${toolName}-alias)
	endforeach()
endfunction()

function(AddDirectoryAliases targetName systemName primaryArchName archNames)
	set(aliasesName ${targetName}-directory-aliases)
	add_custom_target(${aliasesName} ALL)
	add_dependencies(${targetName} ${aliasesName})
	add_dependencies(${aliasesName} ${targetName}-binaries)

	set(referenceName "${primaryArchName}-${systemName}")

	foreach(archName ${archNames})
		set(aliasDir "${archName}-${systemName}")
		set(aliasPath "${CMAKE_INSTALL_PREFIX}/${aliasDir}")
		set(aliasName "${targetName}-${aliasDir}")

		add_custom_target(${aliasName}-directory
			ALL
			COMMAND 
				${CMAKE_COMMAND} -E make_directory
					"${aliasPath}"
			DEPENDS ${targetName}-binaries
		)

		add_dependencies(${aliasesName} ${aliasName}-directory)

		add_custom_target(${aliasName}-lib-directory
			ALL
			COMMAND
				${CMAKE_COMMAND} -E make_directory
					"${aliasPath}/lib"
			DEPENDS ${aliasName}-directory
		)

		add_dependencies(${aliasesName} ${aliasName}-lib-directory)

		add_custom_target(${aliasName}-ldscripts-directory
			ALL
			COMMAND
				${CMAKE_COMMAND} -E remove_directory
					"${aliasPath}/lib/ldscripts"
			COMMAND
				${CMAKE_COMMAND} -E create_symlink
					"../../${referenceName}/lib/ldscripts" "${aliasPath}/lib/ldscripts"
			DEPENDS ${aliasName}-lib-directory
		)

		add_dependencies(${aliasesName} ${aliasName}-ldscripts-directory)
	endforeach()
endfunction()

function(DeleteUselessFiles targetName filePaths)
	foreach(filePath IN LISTS filePaths)
		list(APPEND deleteCommands
			COMMAND
				${CMAKE_COMMAND} -E remove "${CMAKE_INSTALL_PREFIX}/${filePath}"
		)
	endforeach()

	set(deletesName ${targetName}-deletes)

	add_custom_target(${deletesName}
		ALL
		${deleteCommands}
		DEPENDS ${targetName}-binaries
	)

	add_dependencies(${targetName} ${deletesName})
endfunction()

macro(AddCompilerFlags NAME LANGS)
	foreach(LANG IN ITEMS ${LANGS})
		foreach(FLAG IN ITEMS ${ARGN})
			string(TOUPPER "FLAG_${FLAG}" FLAG_SLUG)
			string(REGEX REPLACE "[^A-Z0-9]" "_" FLAG_SLUG "${FLAG_SLUG}")
			string(REGEX REPLACE "_+" "_" FLAG_SLUG "${FLAG_SLUG}")

			if ("${${FLAG_SLUG}}" STREQUAL "")
				check_compiler_flag("${LANG}" "${FLAG}" ${FLAG_SLUG})
			endif()

			if (${FLAG_SLUG})
				list(APPEND ${NAME}_${LANG}_FLAGS "${FLAG}")
			endif()
		endforeach()
	endforeach()
endmacro()

macro(AddCompilerDefinitions NAME)
	foreach(FLAG IN ITEMS ${ARGN})
		list(APPEND ${NAME}_DEFINITIONS ${FLAG})
	endforeach()
endmacro()

macro(AddConfigureEnv NAME)
	foreach(VAR IN ITEMS ${ARGN})
		list(APPEND ${NAME}_ENV "${VAR}")
	endforeach()
endmacro()

macro(AddToolConfigureEnv NAME VALUE)
	AddConfigureEnv("CONFIGURE" "${NAME}=${VALUE}")
endmacro()

macro(AddTripleToolConfigureEnv NAME PATH)
	find_program(PATH_TRIPLE_${NAME} NAMES "${TRIPLE_HOST}-${PATH}")

	if (PATH_TRIPLE_${NAME})
		set(TRIPLE_${NAME} "${PATH_TRIPLE_${NAME}}")
	else()
		set(TRIPLE_${NAME} "${PATH}")
	endif()

	AddToolConfigureEnv("${NAME}" "${TRIPLE_${NAME}}")
endmacro()

macro(EnableConfigureLTO NAME)
	if (USE_LTO)
		list(APPEND ${NAME}_C_FLAGS ${LTO_FLAGS})

		if (YOKAI_C_COMPILER_MINGW)
			AddCompilerDefinitions("${NAME}" "-Dffs=__builtin_ffs")
		endif()

		list(APPEND ${NAME}_EXE_LINKER_FLAGS ${${NAME}_C_FLAGS})
	endif()
endmacro()

macro(AddCompilerConfigureEnv NAME LANGS)
	ListToString("${NAME}_DEFINITIONS")

	foreach(LANG IN ITEMS ${LANGS})
		list(APPEND ${NAME}_${LANG}_FLAGS ${MOLD_COMPILER_FLAGS} ${${NAME}_DEFINITIONS})

		ListToString("${NAME}_${LANG}_FLAGS")

		AddConfigureEnv("${NAME}" "CFLAGS=${${NAME}_${LANG}_FLAGS_STRING}")
	endforeach()

	list(APPEND ${NAME}_EXE_LINKER_FLAGS ${MOLD_EXE_LINKER_FLAGS})

	ListToString("${NAME}_EXE_LINKER_FLAGS")

	AddConfigureEnv("${NAME}" "LDFLAGS=${${NAME}_EXE_LINKER_FLAGS_STRING}")
endmacro()

macro(AddTargetConfigureArgs NAME)
	list(APPEND ${NAME}_ARGS
			"--target=${TRIPLE_TARGET}"
			"--enable-targets=${CONFIGURE_TRIPLE_TARGETS}"
			"--program-prefix=${CONFIGURE_PROGRAM_PREFIX}"
	)
endmacro()

macro(AddCompilerCmakeArgs NAME LANGS)
	foreach(LANG IN ITEMS ${LANGS})
		list(APPEND ${NAME}_${LANG}_FLAGS ${EP_${LANG}_FLAGS} ${MOLD_COMPILER_FLAGS})

		ListToString(${NAME}_${LANG}_FLAGS)

		list(APPEND ${NAME}_ARGS 
			"-DCMAKE_${LANG}_COMPILER_LAUNCHER=${EP_COMPILER_LAUNCHER}"
			"-DCMAKE_${LANG}_COMPILER=${EP_${LANG}_COMPILER}"
			"-DCMAKE_${LANG}_COMPILER_TARGET=${TRIPLE_BUILD}"
			"-DCMAKE_${LANG}_FLAGS=${${NAME}_${LANG}_FLAGS_STRING}"
		)
	endforeach()

	list(APPEND ${NAME}_EXE_LINKER_FLAGS ${EP_EXE_LINKER_FLAGS} ${MOLD_EXE_LINKER_FLAGS})

	ListToString(${NAME}_EXE_LINKER_FLAGS)

	list(APPEND ${NAME}_ARGS "-DCMAKE_EXE_LINKER_FLAGS=${${NAME}_EXE_LINKER_FLAGS_STRING}")
endmacro()

function(SetLlvmTargetsToBuild archNames separator)
	set(x86_64_LLVM "X86")
	set(i686_LLVM "X86")
	set(arm_LLVM "ARM")

	set(LLVM_targets)

	foreach(archName IN ITEMS ${archNames})
		set(LLVM_target "${${archName}_LLVM}")
		if (NOT "${LLVM_target}" IN_LIST LLVM_targets)
			list(APPEND LLVM_targets "${LLVM_target}")
		endif()
	endforeach()

	list(JOIN LLVM_targets "${separator}" LLVM_TARGETS_TO_BUILD)
	set(LLVM_TARGETS_TO_BUILD "${LLVM_TARGETS_TO_BUILD}" PARENT_SCOPE)
endfunction()
