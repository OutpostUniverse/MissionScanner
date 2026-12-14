# To see a list of available make targets from bash, type:
# make <space> <tab> <tab>


include makefile-generic.mk


# Set default compiler toolchain (can still override from command line)
config := clang


CPPFLAGS := -IOP2Utility/OP2Utility/include/
CXXFLAGS := -std=c++23 -O2 -g -Wall -Wno-unknown-pragmas
LDFLAGS := -LOP2Utility/
LDLIBS := -lOP2Utility

.PHONY: all op2utility clean-op2utility clean-all-op2utility

all: missionScanner

op2utility:
	+$(MAKE) -C OP2Utility/ CXX="$(CXX)"

clean-op2utility:
	$(MAKE) -C OP2Utility/ CXX="$(CXX)" clean

clean-all-op2utility:
	$(MAKE) -C OP2Utility/ CXX="$(CXX)" clean-all

clean: clean-op2utility
clean-all: clean-all-op2utility

$(call DefineProject,missionScanner,missionScanner.exe,appMissionScanner/)

$(missionScanner_outputFile): | op2utility


.PHONY: run

run:
	"./$(missionScanner_outputFile)" "$(Outpost2Path)"
