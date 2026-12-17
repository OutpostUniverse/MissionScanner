
# Implements generic declarative project syntax, used to build a wide
# variety of projects, with dependency tracking, and out of source builds.
#
# Example syntax:
#   include makefile-generic.mk
#
#   projectName_CXXFLAGS := -g
#
#   $(call DefineProject,projectName,sourceFolder,outputFile.lib)


# Default build and clean targets
.PHONY: default all clean clean-all source
.DEFAULT_GOAL := all
default: all


#### Compiler configurations ####
# Allow for easily setting a compiler toolchain (gcc, clang, mingw)
# Example (from main Makefile):
#   toolchain := mingw
# Example (from command line, overrides main file):
#   make toolchain=mingw

# Inherit from environment
default_CXX := $(CXX)
default_CC := $(CC)

gcc_CXX := g++
gcc_CC := gcc

clang_CXX := clang++
clang_CC := clang

mingw_CXX := i686-w64-mingw32-g++
mingw_CC := i686-w64-mingw32-gcc

mingw_exeSuffix := .exe
mingw_runPrefix := wine


# Set default toolchain name
toolchain ?= default

# Set global variables based on selected toolchain name
CXX = $($(toolchain)_CXX)
CC = $($(toolchain)_CC)


#### General compile rules ####
# These rules are for auto depedency tracked rebuilds (with out of source build support).
# These rules assume dependencies and flags are set elsewhere.
# See `DefineProject` macro for defining project dependencies.

createOutputDir = mkdir -p "$(@D)"

# Variables to track dependencies
dependencyFlags = -MD -MP
dependencyPostCompile = mv -f $(@:.o=.d) $(@:.o=.dep) && touch $@

# Main source language compile rules (with dependency generation where possible)
COMPILE.c = $(CC) $(OUTPUT_OPTION) $(dependencyFlags) $(CPPFLAGS) $(CFLAGS) $(TARGET_ARCH) -c $<
COMPILE.cpp = $(CXX) $(OUTPUT_OPTION) $(dependencyFlags) $(CPPFLAGS) $(CXXFLAGS) $(TARGET_ARCH) -c $<

# Clear suffix rules
# This prevents confusing error messages when a target name is mistyped
# Without this Make would attempted to build targetName.o with no prerequisites
.SUFFIXES:

## Rules to build various final target ouputs ##

%:
	@$(createOutputDir)
	$(CXX) -o "$@" $^ $(LDFLAGS) $(LDLIBS)

%.dll:
	@$(createOutputDir)
	$(CXX) -o "$@" $^ -shared $(LDFLAGS) $(LDLIBS)

%.lib:
	@$(createOutputDir)
	ar rcs "$@" $^

# Rule to build intermediate files from C
%.c.o:
	@$(createOutputDir)
	$(COMPILE.c)
	@$(dependencyPostCompile)

# Rule to build intermediate files from C++
%.cpp.o:
	@$(createOutputDir)
	$(COMPILE.cpp)
	@$(dependencyPostCompile)

# Ensure missing dependency files don't generate a warning
# (Missing dependency files will cause a rebuild of the associated source file)
.PRECIOUS: %.dep
%.dep: ;


#### Project auto dependency support ####
# This allows a project name and source directory to be defined, and then
# searches for all source files and creates a dependency graph and default
# project build and clean targets.
# This assumes project specific flags (or default flags) are defined externally.


# Set default build directory
buildDir ?= .build

# DefineProject(ProjectName, SourceFolder, [Output], [Dependencies])
# Uses project specific flags (or global defaults without "ProjectName_" prefix):
#   ProjectName_CPPFLAGS
#   ProjectName_CXXFLAGS
#   ProjectName_LDFLAGS
#   ProjectName_LDLIBS
DefineProject = $(eval $(call ProjectCommon,$(1),$(2),$(3),$(4)))

# ProjectUnitTest(UnitTestProjectName, UnitTestSourceFolder, BaseProjectName)
DefineProjectUnitTest = $(eval $(call ProjectUnitTest,$(1),$(2),$(3)))

define ProjectCommon
$(call ProjectVariablesGlobal,$(1),$(2),$(3),$(4))
$(call ProjectVariablesTargetSpecific,$(1))
$(call ProjectTargetsReal,$(1))
$(call ProjectTargetsPhony,$(1))
$(call ProjectTargetsChained,$(1))
endef


define ProjectVariablesGlobal
# Parameters
$(1)_sourceDir := $(2)
$(1)_outputFile := $(3)
$(1)_dependencies := $(4)

# Source folders of dependencies for header includes
$(1)_inputSourceFolders := $$(foreach dependency,$$($(1)_dependencies),$$($$(dependency)_sourceDir))
$(1)_inputSourceFolderIncludeOptions := $$(foreach dependency,$$($(1)_dependencies),-I$$($$(dependency)_sourceDir))

# Outputs of dependencies
$(1)_inputs := $$(foreach dependency,$$($(1)_dependencies),$$($$(dependency)_outputFile))

# Toolchain flags
$(1)_CPPFLAGS ?= $(CPPFLAGS) $$($(1)_DEFINES) $$($(1)_inputSourceFolderIncludeOptions)
$(1)_CXXFLAGS ?= $(CXXFLAGS)
$(1)_LDFLAGS ?= $(LDFLAGS)
$(1)_LDLIBS ?= $(LDLIBS)

$(1)_outputDir := $(buildDir)/$(toolchain)/$(1)/
$(1)_intermediateDir := $$($(1)_outputDir)intermediate/

# Source files (directory scan)
$(1)_sourceFiles_c := $$(shell find $$($(1)_sourceDir) -name '*.c')
$(1)_sourceFiles_cpp := $$(shell find $$($(1)_sourceDir) -name '*.cpp')
$(1)_sourceFiles_asm := $$(shell find $$($(1)_sourceDir) -name '*.asm')
# Source files (combined list)
$(1)_sourceFiles := $$($(1)_sourceFiles_c) $$($(1)_sourceFiles_cpp) $$($(1)_sourceFiles_asm)

# Intermediate files (object and dependency files)
$(1)_objectFiles := $$(patsubst $$($(1)_sourceDir)%,$$($(1)_intermediateDir)%.o,$$($(1)_sourceFiles))
$(1)_dependencyFiles := $$(patsubst %.o,%.dep,$$($(1)_objectFiles))

$(1)_outputFile := $$(if $$($(1)_outputFile),$$($(1)_outputFile),$$($(1)_outputDir)$(1)$$($(toolchain)_exeSuffix))
endef


define ProjectVariablesTargetSpecific
# Project build outputs inherit project specific variables
# Compiled outputs (.o)
$$($(1)_objectFiles): CPPFLAGS := $$($(1)_CPPFLAGS)
$$($(1)_objectFiles): CXXFLAGS := $$($(1)_CXXFLAGS)
# Linked outputs (.exe, .dll)  (not used by .lib)
$$($(1)_outputFile): LDFLAGS := $$($(1)_LDFLAGS)
$$($(1)_outputFile): LDLIBS := $$($(1)_LDLIBS)
endef


define ProjectTargetsReal
# Output may be executable (.exe), shared library (.dll, .so), or static library (.lib, .a)
# All outputs depend on project object files, and may depend on static library inputs
# Real dependencies must be listed, as phony intermediate rules hide dependencies
$$($(1)_outputFile): $$($(1)_objectFiles) $$($(1)_inputs)

# Object files depend on source and dependency files
$$($(1)_objectFiles): $$($(1)_intermediateDir)%.o: $$($(1)_sourceDir)% $$($(1)_intermediateDir)%.dep

# Include all generated dependency info
# (The `wildcard` will filter out files that don't exist to avoid warnings)
include $$(wildcard $$($(1)_dependencyFiles))
endef


define ProjectTargetsPhony
# Define high level targets (project name, not actual output files)
.PHONY: $(1) intermediate-$(1) clean-$(1) clean-all-$(1) source-$(1)

# Project specific build rule (for actual output file)
$(1): $$($(1)_outputFile)

# Intermediate target depends on all object files
intermediate-$(1): $$($(1)_objectFiles)

## Project specific clean rules ##
clean-$(1):
	rm -fr "$$($(1)_intermediateDir)"
clean-all-$(1): clean-$(1)
	rm -f "$$($(1)_outputFile)"

# Simple rule to show source files found in scan of project folder
source-$(1):
	@printf "\nProject source files: $(1)\n"
	@printf "\n$$(strip $$($(1)_sourceFiles))\n\n" | sed -e 's/ /\n  /g; s/^/  /'
endef


define ProjectTargetsChained
# Master clean rules clean this project
clean: clean-$(1)
clean-all: clean-all-$(1)

# Show source files for every configured project
source: source-$(1)
endef


#### Google Test support ####

gtest_includeDir := /usr/src/googletest/googletest/include/
gmock_includeDir := /usr/src/googletest/googlemock/include/

gtest_link_LDLIBS := -lgmock_main -lgtest -lgmock

.PHONY: install-source-gtest

install-source-gtest:
	apt install googletest


#### Unit Test project support ####

define ProjectUnitTest
# Unit Test Project specific flags
$(1)_CPPFLAGS ?= $$($(3)_CPPFLAGS) $$($(1)_inputSourceFolderIncludeOptions) -I$(gtest_includeDir) -I$(gmock_includeDir)
$(1)_CXXFLAGS ?= $$($(3)_CXXFLAGS)
$(1)_LDFLAGS ?= $$($(3)_LDFLAGS)
$(1)_LDLIBS ?= $$($(3)_LDLIBS) $(gtest_link_LDLIBS)

# Define the Unit Test project
$(call ProjectCommon,$(1),$(2),,$(3))

# Define unit test building rules
.PHONY: test
# Master rule to build all unit tests
test: $(1)

# Define unit test running rules
.PHONY: check check-$(1)
# Rule to run this specific unit test
check-$(1): $(1)
	$($(toolchain)_runPrefix) "$$($(1)_outputFile)"
# Master rule to run all unit tests
check: check-$(1)
endef


#### Docker commands ####
# Used to build and publish Docker images, which set a standard build/test environment

# DefineProjectDockerImage(imageBuildFolder, imageTagName, imageTagVersion)
DefineProjectDockerImage = $(eval $(call ProjectDockerImage,$(1),$(2),$(3)))

define ProjectDockerImage
.PHONY: docker-build-image docker-push

docker-build-image:
	docker build "$(1)" --tag $(2):latest
docker-push:
	docker login
	docker tag $(2):latest $(2):$(3)
	docker push $(2):$(3)
	docker push $(2):latest
endef
