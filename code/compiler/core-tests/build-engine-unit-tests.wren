// <copyright file="build-engine-unit-tests.wren" company="Soup">
// Copyright (c) Soup. All rights reserved.
// </copyright>

import "soup-test" for SoupTest
import "soup|build-utils:./path" for Path
import "soup|build-utils:./build-operation" for BuildOperation
import "../../test/assert" for Assert
import "../core/approved-operation" for ApprovedOperation
import "../core/build-engine" for BuildEngine
import "../core/mock-compiler" for MockCompiler
import "../core/build-arguments" for BuildArguments, BuildOptimizationLevel, BuildTargetType, SourceFile, HeaderFileSet
import "../core/compile-arguments" for ModuleInterfaceUnitCompileArguments, LanguageStandard, OptimizationLevel, ResourceCompileArguments, SharedCompileArguments, TranslationUnitCompileArguments
import "../core/link-arguments" for LinkArguments, LinkTarget

/// <summary>
/// A compiler with one scan that has an approved process and one that has none
/// </summary>
class ApprovedScanCompiler is MockCompiler {
	construct new() {
		super()
	}

	CreateScanDependenciesOperations(arguments) {
		return [
			ApprovedOperation.new(
				"Approved",
				Path.new("MockWorkingDirectory"),
				Path.new("MockScanDeps.exe"),
				[],
				[],
				[],
				[
					{ "Name": "helper.exe", "Reason": "The scanner leaves it." },
				]),
			BuildOperation.new(
				"Plain",
				Path.new("MockWorkingDirectory"),
				Path.new("MockScanDeps.exe"),
				[],
				[],
				[]),
		]
	}
}

class BuildEngineUnitTests {
	construct new() {
	}

	RunTests() {
		System.print("BuildEngineUnitTests.Initialize_Success()")
		this.Initialize_Success()
		System.print("BuildEngineUnitTests.Pass1_Library_MultipleFiles()")
		this.Pass1_Library_MultipleFiles()
		System.print("BuildEngineUnitTests.Pass2_WindowsApplication()")
		this.Pass2_WindowsApplication()
		System.print("BuildEngineUnitTests.Pass2_WindowsApplicationWithResource()")
		this.Pass2_WindowsApplicationWithResource()
		System.print("BuildEngineUnitTests.Pass2_Executable()")
		this.Pass2_Executable()
		System.print("BuildEngineUnitTests.Pass2_Library_PublicHeaderFiles()")
		this.Pass2_Library_PublicHeaderFiles()
		System.print("BuildEngineUnitTests.Pass2_Library_MultipleFiles()")
		this.Pass2_Library_MultipleFiles()
		System.print("BuildEngineUnitTests.Pass2_Library_ModuleInterface()")
		this.Pass2_Library_ModuleInterface()
		System.print("BuildEngineUnitTests.Pass2_Library_ModuleInterface_WithPartitions()")
		this.Pass2_Library_ModuleInterface_WithPartitions()
		System.print("BuildEngineUnitTests.Pass2_Library_ModuleInterface_WithPartitions_TransitiveImport()")
		this.Pass2_Library_ModuleInterface_WithPartitions_TransitiveImport()
		System.print("BuildEngineUnitTests.Pass2_Library_ModuleInterfaceNoSource()")
		this.Pass2_Library_ModuleInterfaceNoSource()
		System.print("BuildEngineUnitTests.Pass1_WrapperKeepsApprovedProcesses()")
		this.Pass1_WrapperKeepsApprovedProcesses()
	}

	Initialize_Success() {
		SoupTest.initialize()

		var compiler = MockCompiler.new()
		var uut = BuildEngine.new(compiler)
	}

	Pass1_Library_MultipleFiles() {
		SoupTest.initialize()
		var globalState = SoupTest.globalState

		// Setup dependencies table
		var dependenciesTable = {}
		globalState["Dependencies"] = dependenciesTable
		dependenciesTable["Tool"] = {
			"mwasplund|parse-modules": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/parse-modules.exe"
					}
				}
			}
		}

		// Register the mock compiler
		var compiler = MockCompiler.new()

		// Setup the build arguments
		var arguments = BuildArguments.new()
		arguments.TargetName = "Library"
		arguments.TargetSystem = "Unix"
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.BinaryDirectory = Path.new("bin/")
		arguments.SourceFiles = [
			SourceFile.new(Path.new("TestFile1.cpp"), Path.new("./"), null, false, null, []),
			SourceFile.new(Path.new("TestFile2.cpp"), Path.new("./"), null, false, null, []),
			SourceFile.new(Path.new("TestFile3.cpp"), Path.new("./"), null, false, null, []),
		]
		arguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]

		var uut = BuildEngine.new(compiler)
		var result = uut.ExecutePass1(arguments)

		// Verify expected logs
		Assert.ListEqual(
			[
				"INFO: Generate Scan Dependencies Operation: ./TestFile1.cpp",
				"INFO: Generate Scan Dependencies Operation: ./TestFile2.cpp",
				"INFO: Generate Scan Dependencies Operation: ./TestFile3.cpp",
			],
			SoupTest.logs)

		// Setup the shared arguments
		var expectedScanDependenciesArguments = SharedCompileArguments.new()
		expectedScanDependenciesArguments.Standard = LanguageStandard.CPP20
		expectedScanDependenciesArguments.ObjectDirectory = Path.new("obj/")
		expectedScanDependenciesArguments.SourceRootDirectory = Path.new("C:/source/")
		expectedScanDependenciesArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedScanDependenciesArguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]

		var expectedTranslationUnit1Arguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnit1Arguments.SourceFile = Path.new("TestFile1.cpp")
		expectedTranslationUnit1Arguments.TargetFile = Path.new("obj/TestFile1.mock.obj")

		var expectedTranslationUnit2Arguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnit2Arguments.SourceFile = Path.new("TestFile2.cpp")
		expectedTranslationUnit2Arguments.TargetFile = Path.new("obj/TestFile2.mock.obj")

		var expectedTranslationUnit3Arguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnit3Arguments.SourceFile = Path.new("TestFile3.cpp")
		expectedTranslationUnit3Arguments.TargetFile = Path.new("obj/TestFile3.mock.obj")

		expectedScanDependenciesArguments.TranslationUnits = [
			expectedTranslationUnit1Arguments,
			expectedTranslationUnit2Arguments,
			expectedTranslationUnit3Arguments,
		]

		// Verify expected compiler calls
		Assert.ListEqual(
			[
				expectedScanDependenciesArguments,
			],
			compiler.GetScanDependenciesRequests())

		// Verify build state
		var expectedPreprocessorOperations = [
			ApprovedOperation.new(
				"Scan MockScanDeps: 0",
				Path.new("MockWorkingDirectory"),
				Path.new("/TARGET/parse-modules.exe"),
				[
					"--",
					"./MockScanDeps.exe",
					"Arguments",
				],
				[
					Path.new("TestFile1.cpp"),
				],
				[
				],
				[]),
			ApprovedOperation.new(
				"Scan MockScanDeps: 0",
				Path.new("MockWorkingDirectory"),
				Path.new("/TARGET/parse-modules.exe"),
				[
					"--",
					"./MockScanDeps.exe",
					"Arguments",
				],
				[
					Path.new("TestFile2.cpp"),
				],
				[
				],
				[]),
			ApprovedOperation.new(
				"Scan MockScanDeps: 0",
				Path.new("MockWorkingDirectory"),
				Path.new("/TARGET/parse-modules.exe"),
				[
					"--",
					"./MockScanDeps.exe",
					"Arguments",
				],
				[
					Path.new("TestFile3.cpp"),
				],
				[
				],
				[]),
		]

		Assert.ListEqual(
			expectedPreprocessorOperations,
			result)
	}

	Pass2_WindowsApplication() {
		// Setup the input build state
		SoupTest.initialize()
		var globalState = SoupTest.globalState

		// Setup dependencies table
		var dependenciesTable = {}
		globalState["Dependencies"] = dependenciesTable
		dependenciesTable["Tool"] = {
			"mwasplund|mkdir": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/mkdir.exe"
					}
				}
			}
		}

		// Register the mock compiler
		var compiler = MockCompiler.new()

		// Setup the build arguments
		var arguments = BuildArguments.new()
		arguments.TargetName = "Program"
		arguments.TargetSystem = "Win32"
		arguments.TargetType = BuildTargetType.WindowsApplication
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.BinaryDirectory = Path.new("bin/")
		arguments.SourceFiles = [
			SourceFile.new(Path.new("TestFile.cpp"), Path.new("./"), null, false, null, []),
		]
		arguments.OptimizationLevel = BuildOptimizationLevel.None
		arguments.LinkDependencies = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]

		var uut = BuildEngine.new(compiler)

		var result = uut.ExecutePass2(arguments)

		// Verify expected logs
		Assert.ListEqual(
			[
				"INFO: Generate Compile Operation: ./TestFile.cpp",
				"INFO: CoreLink",
				"INFO: Linking target",
				"INFO: Generate Link Operation: ./bin/Program.exe",
			],
			SoupTest.logs)

		var expectedCompileArguments = SharedCompileArguments.new()
		expectedCompileArguments.Standard = LanguageStandard.CPP20
		expectedCompileArguments.Optimize = OptimizationLevel.None
		expectedCompileArguments.ObjectDirectory = Path.new("obj/")
		expectedCompileArguments.SourceRootDirectory = Path.new("C:/source/")
		expectedCompileArguments.TargetRootDirectory = Path.new("C:/target/")

		var expectedTranslationUnitArguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnitArguments.SourceFile = Path.new("TestFile.cpp")
		expectedTranslationUnitArguments.TargetFile = Path.new("obj/TestFile.mock.obj")

		expectedCompileArguments.TranslationUnits = [
			expectedTranslationUnitArguments,
		]

		var expectedLinkArguments = LinkArguments.new()
		expectedLinkArguments.TargetType = LinkTarget.WindowsApplication
		expectedLinkArguments.TargetFile = Path.new("bin/Program.exe")
		expectedLinkArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedLinkArguments.ObjectFiles = [
			Path.new("obj/TestFile.mock.obj"),
		]
		expectedLinkArguments.LibraryFiles = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]

		// Verify expected compiler calls
		Assert.ListEqual([
				expectedCompileArguments,
			],
			compiler.GetCompileRequests())
		Assert.ListEqual([
				expectedLinkArguments,
			],
			compiler.GetLinkRequests())

		var expectedBuildOperations = [
			BuildOperation.new(
				"MakeDir [./obj/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./obj/",
				],
				[],
				[
					Path.new("./obj/"),
				]),
			BuildOperation.new(
				"MakeDir [./bin/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./bin/",
				],
				[],
				[
					Path.new("./bin/"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile.cpp"),
				],
				[
					Path.new("obj/TestFile.mock.obj"),
				]),
			BuildOperation.new(
				"MockLink: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockLinker.exe"),
				[
					"Arguments",
				],
				[
					Path.new("InputFile.in"),
				],
				[
					Path.new("OutputFile.out"),
				]),
		]

		Assert.ListEqual(
			expectedBuildOperations,
			result.BuildOperations)

		Assert.MapEqual(
			{},
			result.ModuleDependencies)

		Assert.ListEqual(
			[],
			result.LinkDependencies)

		Assert.ListEqual(
			[
				Path.new("C:/target/bin/Program.exe"),
			],
			result.RuntimeDependencies)
	}

	Pass2_WindowsApplicationWithResource() {
		SoupTest.initialize()
		var globalState = SoupTest.globalState

		// Setup dependencies table
		var dependenciesTable = {}
		globalState["Dependencies"] = dependenciesTable
		dependenciesTable["Tool"] = {
			"mwasplund|mkdir": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/mkdir.exe"
					}
				}
			}
		}

		// Register the mock compiler
		var compiler = MockCompiler.new()

		// Setup the build arguments
		var arguments = BuildArguments.new()
		arguments.TargetName = "Program"
		arguments.TargetSystem = "Win32"
		arguments.TargetType = BuildTargetType.WindowsApplication
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.BinaryDirectory = Path.new("bin/")
		arguments.SourceFiles = [
			SourceFile.new(Path.new("TestFile.cpp"), Path.new("./"), null, false, null, []),
		]
		arguments.ResourceFile = Path.new("Resources.rc")
		arguments.OptimizationLevel = BuildOptimizationLevel.None
		arguments.LinkDependencies = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]

		var uut = BuildEngine.new(compiler)
		var result = uut.ExecutePass2(arguments)

		// Verify expected logs
		Assert.ListEqual(
			[
				"INFO: Generate Resource File Compile: ./Resources.rc",
				"INFO: Generate Compile Operation: ./TestFile.cpp",
				"INFO: CoreLink",
				"INFO: Linking target",
				"INFO: Generate Link Operation: ./bin/Program.exe",
			],
			SoupTest.logs)

		var expectedCompileArguments = SharedCompileArguments.new()
		expectedCompileArguments.Standard = LanguageStandard.CPP20
		expectedCompileArguments.Optimize = OptimizationLevel.None
		expectedCompileArguments.ObjectDirectory = Path.new("obj/")
		expectedCompileArguments.SourceRootDirectory = Path.new("C:/source/")
		expectedCompileArguments.TargetRootDirectory = Path.new("C:/target/")

		var expectedTranslationUnitArguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnitArguments.SourceFile = Path.new("TestFile.cpp")
		expectedTranslationUnitArguments.TargetFile = Path.new("obj/TestFile.mock.obj")

		expectedCompileArguments.TranslationUnits = [
			expectedTranslationUnitArguments,
		]

		expectedCompileArguments.ResourceFile = ResourceCompileArguments.new()
		expectedCompileArguments.ResourceFile.SourceFile = Path.new("Resources.rc")
		expectedCompileArguments.ResourceFile.TargetFile = Path.new("obj/Resources.mock.res")

		var expectedLinkArguments = LinkArguments.new()
		expectedLinkArguments.TargetType = LinkTarget.WindowsApplication
		expectedLinkArguments.TargetFile = Path.new("bin/Program.exe")
		expectedLinkArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedLinkArguments.ObjectFiles = [
			Path.new("obj/Resources.mock.res"),
			Path.new("obj/TestFile.mock.obj"),
		]
		expectedLinkArguments.LibraryFiles = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]

		// Verify expected compiler calls
		Assert.ListEqual(
			[
				expectedCompileArguments,
			],
			compiler.GetCompileRequests())
		Assert.ListEqual(
			[
				expectedLinkArguments,
			],
			compiler.GetLinkRequests())

		var expectedBuildOperations = [
			BuildOperation.new(
				"MakeDir [./obj/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./obj/",
				],
				[],
				[
					Path.new("./obj/"),
				]),
			BuildOperation.new(
				"MakeDir [./bin/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./bin/",
				],
				[],
				[
					Path.new("./bin/"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile.cpp"),
				],
				[
					Path.new("obj/TestFile.mock.obj"),
				]),
			BuildOperation.new(
				"MockLink: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockLinker.exe"),
				[
					"Arguments",
				],
				[
					Path.new("InputFile.in"),
				],
				[
					Path.new("OutputFile.out"),
				]),
		]

		Assert.ListEqual(
			expectedBuildOperations,
			result.BuildOperations)

		Assert.MapEqual(
			{},
			result.ModuleDependencies)

		Assert.ListEqual(
			[],
			result.LinkDependencies)

		Assert.ListEqual(
			[
				Path.new("C:/target/bin/Program.exe"),
			],
			result.RuntimeDependencies)
	}

	Pass2_Executable() {
		SoupTest.initialize()
		var globalState = SoupTest.globalState

		// Setup dependencies table
		var dependenciesTable = {}
		globalState["Dependencies"] = dependenciesTable
		dependenciesTable["Tool"] = {
			"mwasplund|mkdir": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/mkdir.exe"
					}
				}
			}
		}

		// Register the mock compiler
		var compiler = MockCompiler.new()

		// Setup the build arguments
		var arguments = BuildArguments.new()
		arguments.TargetName = "Program"
		arguments.TargetSystem = "Unix"
		arguments.TargetType = BuildTargetType.Executable
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.BinaryDirectory = Path.new("bin/")
		arguments.SourceFiles = [
			SourceFile.new(Path.new("TestFile.cpp"), Path.new("./"), null, false, null, []),
		]
		arguments.OptimizationLevel = BuildOptimizationLevel.None
		arguments.LinkDependencies = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]

		var uut = BuildEngine.new(compiler)
		var result = uut.ExecutePass2(arguments)

		// Verify expected logs
		Assert.ListEqual(
			[
				"INFO: Generate Compile Operation: ./TestFile.cpp",
				"INFO: CoreLink",
				"INFO: Linking target",
				"INFO: Generate Link Operation: ./bin/Program",
			],
			SoupTest.logs)

		var expectedCompileArguments = SharedCompileArguments.new()
		expectedCompileArguments.Standard = LanguageStandard.CPP20
		expectedCompileArguments.Optimize = OptimizationLevel.None
		expectedCompileArguments.ObjectDirectory = Path.new("obj/")
		expectedCompileArguments.SourceRootDirectory = Path.new("C:/source/")
		expectedCompileArguments.TargetRootDirectory = Path.new("C:/target/")

		var expectedTranslationUnitArguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnitArguments.SourceFile = Path.new("TestFile.cpp")
		expectedTranslationUnitArguments.TargetFile = Path.new("obj/TestFile.mock.obj")

		expectedCompileArguments.TranslationUnits = [
			expectedTranslationUnitArguments,
		]

		var expectedLinkArguments = LinkArguments.new()
		expectedLinkArguments.TargetType = LinkTarget.Executable
		expectedLinkArguments.TargetFile = Path.new("bin/Program")
		expectedLinkArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedLinkArguments.ObjectFiles = [
				Path.new("obj/TestFile.mock.obj"),
		]
		expectedLinkArguments.LibraryFiles = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]

		// Verify expected compiler calls
		Assert.ListEqual(
			[
				expectedCompileArguments,
			],
			compiler.GetCompileRequests())
		Assert.ListEqual(
			[
				expectedLinkArguments,
			],
			compiler.GetLinkRequests())

		var expectedBuildOperations = [
			BuildOperation.new(
				"MakeDir [./obj/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./obj/",
				],
				[],
				[
					Path.new("./obj/"),
				]),
			BuildOperation.new(
				"MakeDir [./bin/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./bin/",
				],
				[],
				[
					Path.new("./bin/"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile.cpp"),
				],
				[
					Path.new("obj/TestFile.mock.obj"),
				]),
			BuildOperation.new(
				"MockLink: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockLinker.exe"),
				[
					"Arguments",
				],
				[
					Path.new("InputFile.in"),
				],
				[
					Path.new("OutputFile.out"),
				]),
		]

		Assert.ListEqual(
			expectedBuildOperations,
			result.BuildOperations)

		Assert.MapEqual(
			{},
			result.ModuleDependencies)

		Assert.ListEqual(
			[],
			result.LinkDependencies)

		Assert.ListEqual(
			[
				Path.new("C:/target/bin/Program"),
			],
			result.RuntimeDependencies)
	}

	Pass2_Library_PublicHeaderFiles() {
		SoupTest.initialize()
		var globalState = SoupTest.globalState

		// Setup dependencies table
		var dependenciesTable = {}
		globalState["Dependencies"] = dependenciesTable
		dependenciesTable["Tool"] = {
			"mwasplund|copy": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/copy.exe"
					}
				}
			},
			"mwasplund|mkdir": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/mkdir.exe"
					}
				}
			}
		}

		// Register the mock compiler
		var compiler = MockCompiler.new()

		// Setup the build arguments
		var arguments = BuildArguments.new()
		arguments.TargetName = "Library"
		arguments.TargetSystem = "Win32"
		arguments.TargetType = BuildTargetType.StaticLibrary
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.BinaryDirectory = Path.new("bin/")
		arguments.SourceFiles = [
			SourceFile.new(Path.new("TestFile1.cpp"), Path.new("./"), null, false, null, []),
		]
		arguments.PublicHeaderSets = [
			HeaderFileSet.new(
				Path.new("./"),
				null,
				[
					Path.new("TestFile1.h"),
					Path.new("TestFile2.h"),
				]),
			HeaderFileSet.new(
				Path.new("SubFolder/"),
				Path.new("TargetFolder/"),
				[
					Path.new("TestFile3.h"),
				]),
		]
		arguments.OptimizationLevel = BuildOptimizationLevel.Size
		arguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		arguments.ModuleDependencies = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}
		arguments.LinkDependencies = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]

		var uut = BuildEngine.new(compiler)
		var result = uut.ExecutePass2(arguments)

		// Verify expected logs
		Assert.ListEqual(
			[
				"INFO: Generate Compile Operation: ./TestFile1.cpp",
				"INFO: CoreLink",
				"INFO: Linking target",
				"INFO: Generate Link Operation: ./bin/Library.mock.lib",
				"INFO: Setup Public Headers",
				"INFO: Copy Header Set: ./",
				"INFO: Generate Copy Header: ./TestFile1.h",
				"INFO: Generate Copy Header: ./TestFile2.h",
				"INFO: Copy Header Set: ./SubFolder/",
				"INFO: Generate Copy Header: ./TestFile3.h",
			],
			SoupTest.logs)

		// Setup the shared arguments
		var expectedCompileArguments = SharedCompileArguments.new()
		expectedCompileArguments.Standard = LanguageStandard.CPP20
		expectedCompileArguments.Optimize = OptimizationLevel.Size
		expectedCompileArguments.ObjectDirectory = Path.new("obj/")
		expectedCompileArguments.SourceRootDirectory = Path.new("C:/source/")
		expectedCompileArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedCompileArguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		expectedCompileArguments.IncludeModules = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}

		var expectedTranslationUnit1Arguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnit1Arguments.SourceFile = Path.new("TestFile1.cpp")
		expectedTranslationUnit1Arguments.TargetFile = Path.new("obj/TestFile1.mock.obj")

		expectedCompileArguments.TranslationUnits = [
			expectedTranslationUnit1Arguments,
		]

		var expectedLinkArguments = LinkArguments.new()
		expectedLinkArguments.TargetType = LinkTarget.StaticLibrary
		expectedLinkArguments.TargetFile = Path.new("bin/Library.mock.lib")
		expectedLinkArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedLinkArguments.ObjectFiles = [
			Path.new("obj/TestFile1.mock.obj"),
		]

		// Note: There is no need to send along the static libraries for a static library linking
		expectedLinkArguments.LibraryFiles = []

		// Verify expected compiler calls
		Assert.ListEqual(
			[
				expectedCompileArguments,
			],
			compiler.GetCompileRequests())
		Assert.ListEqual(
			[
				expectedLinkArguments,
			],
			compiler.GetLinkRequests())

		// Verify build state
		var expectedBuildOperations = [
			BuildOperation.new(
				"MakeDir [./obj/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./obj/",
				],
				[],
				[
					Path.new("./obj/"),
				]),
			BuildOperation.new(
				"MakeDir [./bin/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./bin/",
				],
				[],
				[
					Path.new("./bin/"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile1.cpp"),
				],
				[
					Path.new("obj/TestFile1.mock.obj"),
				]),
			BuildOperation.new(
				"MockLink: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockLinker.exe"),
				[
					"Arguments",
				],
				[
					Path.new("InputFile.in"),
				],
				[
					Path.new("OutputFile.out"),
				]),
			BuildOperation.new(
				"Copy [C:/source/TestFile1.h] -> [./include/TestFile1.h]",
				Path.new("C:/target/"),
				Path.new("/TARGET/copy.exe"),
				[
					"C:/source/TestFile1.h",
					"./include/TestFile1.h",
				],
				[
					Path.new("C:/source/TestFile1.h"),
				],
				[
					Path.new("include/TestFile1.h"),
				]),
			BuildOperation.new(
				"Copy [C:/source/TestFile2.h] -> [./include/TestFile2.h]",
				Path.new("C:/target/"),
				Path.new("/TARGET/copy.exe"),
				[
					"C:/source/TestFile2.h",
					"./include/TestFile2.h",
				],
				[
					Path.new("C:/source/TestFile2.h"),
				],
				[
					Path.new("include/TestFile2.h"),
				]),
			BuildOperation.new(
				"Copy [C:/source/SubFolder/TestFile3.h] -> [./include/TargetFolder/TestFile3.h]",
				Path.new("C:/target/"),
				Path.new("/TARGET/copy.exe"),
				[
					"C:/source/SubFolder/TestFile3.h",
					"./include/TargetFolder/TestFile3.h",
				],
				[
					Path.new("C:/source/SubFolder/TestFile3.h"),
				],
				[
					Path.new("include/TargetFolder/TestFile3.h"),
				]),
			BuildOperation.new(
				"MakeDir [./include/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./include/",
				],
				[],
				[
					Path.new("./include/"),
				]),
			BuildOperation.new(
				"MakeDir [./include/TargetFolder/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./include/TargetFolder/",
				],
				[],
				[
					Path.new("./include/TargetFolder/"),
				]),
		]

		Assert.ListEqual(
			expectedBuildOperations,
			result.BuildOperations)

		Assert.MapEqual(
			{
				"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
				"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
			},
			result.ModuleDependencies)

		Assert.ListEqual(
			[
				Path.new("C:/target/bin/Library.mock.lib"),
				Path.new("../Other/bin/OtherModule1.mock.a"),
				Path.new("../OtherModule2.mock.a"),
			],
			result.LinkDependencies)

		Assert.ListEqual(
			[],
			result.RuntimeDependencies)

		Assert.Equal(
			null,
			result.TargetFile)
	}

	Pass2_Library_MultipleFiles() {
		SoupTest.initialize()
		var globalState = SoupTest.globalState

		// Setup dependencies table
		var dependenciesTable = {}
		globalState["Dependencies"] = dependenciesTable
		dependenciesTable["Tool"] = {
			"mwasplund|mkdir": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/mkdir.exe"
					}
				}
			}
		}

		// Register the mock compiler
		var compiler = MockCompiler.new()

		// Setup the build arguments
		var arguments = BuildArguments.new()
		arguments.TargetName = "Library"
		arguments.TargetSystem = "Unix"
		arguments.TargetType = BuildTargetType.StaticLibrary
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.BinaryDirectory = Path.new("bin/")
		arguments.SourceFiles = [
			SourceFile.new(Path.new("TestFile1.cpp"), Path.new("./"), null, false, null, []),
			SourceFile.new(Path.new("TestFile2.cpp"), Path.new("./"), null, false, null, []),
			SourceFile.new(Path.new("TestFile3.cpp"), Path.new("./"), null, false, null, []),
		]
		arguments.OptimizationLevel = BuildOptimizationLevel.Size
		arguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		arguments.ModuleDependencies = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}
		arguments.LinkDependencies = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]

		var uut = BuildEngine.new(compiler)
		var result = uut.ExecutePass2(arguments)

		// Verify expected logs
		Assert.ListEqual(
			[
				"INFO: Generate Compile Operation: ./TestFile1.cpp",
				"INFO: Generate Compile Operation: ./TestFile2.cpp",
				"INFO: Generate Compile Operation: ./TestFile3.cpp",
				"INFO: CoreLink",
				"INFO: Linking target",
				"INFO: Generate Link Operation: ./bin/Library.mock.lib",
			],
			SoupTest.logs)

		// Setup the shared arguments
		var expectedCompileArguments = SharedCompileArguments.new()
		expectedCompileArguments.Standard = LanguageStandard.CPP20
		expectedCompileArguments.Optimize = OptimizationLevel.Size
		expectedCompileArguments.ObjectDirectory = Path.new("obj/")
		expectedCompileArguments.SourceRootDirectory = Path.new("C:/source/")
		expectedCompileArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedCompileArguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		expectedCompileArguments.IncludeModules = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}

		var expectedTranslationUnit1Arguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnit1Arguments.SourceFile = Path.new("TestFile1.cpp")
		expectedTranslationUnit1Arguments.TargetFile = Path.new("obj/TestFile1.mock.obj")

		var expectedTranslationUnit2Arguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnit2Arguments.SourceFile = Path.new("TestFile2.cpp")
		expectedTranslationUnit2Arguments.TargetFile = Path.new("obj/TestFile2.mock.obj")

		var expectedTranslationUnit3Arguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnit3Arguments.SourceFile = Path.new("TestFile3.cpp")
		expectedTranslationUnit3Arguments.TargetFile = Path.new("obj/TestFile3.mock.obj")

		expectedCompileArguments.TranslationUnits = [
			expectedTranslationUnit1Arguments,
			expectedTranslationUnit2Arguments,
			expectedTranslationUnit3Arguments,
		]

		var expectedLinkArguments = LinkArguments.new()
		expectedLinkArguments.TargetType = LinkTarget.StaticLibrary
		expectedLinkArguments.TargetFile = Path.new("bin/Library.mock.lib")
		expectedLinkArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedLinkArguments.ObjectFiles = [
			Path.new("obj/TestFile1.mock.obj"),
			Path.new("obj/TestFile2.mock.obj"),
			Path.new("obj/TestFile3.mock.obj"),
		]

		// Note: There is no need to send along the static libraries for a static library linking
		expectedLinkArguments.LibraryFiles = []

		// Verify expected compiler calls
		Assert.ListEqual(
			[
				expectedCompileArguments,
			],
			compiler.GetCompileRequests())
		Assert.ListEqual(
			[
				expectedLinkArguments,
			],
			compiler.GetLinkRequests())

		// Verify build state
		var expectedBuildOperations = [
			BuildOperation.new(
				"MakeDir [./obj/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./obj/",
				],
				[],
				[
					Path.new("./obj/"),
				]),
			BuildOperation.new(
				"MakeDir [./bin/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./bin/",
				],
				[],
				[
					Path.new("./bin/"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile1.cpp"),
				],
				[
					Path.new("obj/TestFile1.mock.obj"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile2.cpp"),
				],
				[
					Path.new("obj/TestFile2.mock.obj"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile3.cpp"),
				],
				[
					Path.new("obj/TestFile3.mock.obj"),
				]),
			BuildOperation.new(
				"MockLink: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockLinker.exe"),
				[
					"Arguments",
				],
				[
					Path.new("InputFile.in"),
				],
				[
					Path.new("OutputFile.out"),
				]),
		]

		Assert.ListEqual(
			expectedBuildOperations,
			result.BuildOperations)

		Assert.MapEqual(
			{
				"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
				"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
			},
			result.ModuleDependencies)

		Assert.ListEqual(
			[
				Path.new("C:/target/bin/Library.mock.lib"),
				Path.new("../Other/bin/OtherModule1.mock.a"),
				Path.new("../OtherModule2.mock.a"),
			],
			result.LinkDependencies)

		Assert.ListEqual(
			[],
			result.RuntimeDependencies)

		Assert.Equal(
			null,
			result.TargetFile)
	}

	Pass2_Library_ModuleInterface() {
		SoupTest.initialize()
		var globalState = SoupTest.globalState

		// Setup dependencies table
		var dependenciesTable = {}
		globalState["Dependencies"] = dependenciesTable
		dependenciesTable["Tool"] = {
			"mwasplund|copy": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/copy.exe"
					}
				}
			},
			"mwasplund|mkdir": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/mkdir.exe"
					}
				}
			}
		}

		// Register the mock compiler
		var compiler = MockCompiler.new()

		// Setup the build arguments
		var arguments = BuildArguments.new()
		arguments.TargetName = "Library"
		arguments.TargetSystem = "Win32"
		arguments.TargetType = BuildTargetType.StaticLibrary
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.BinaryDirectory = Path.new("bin/")
		arguments.SourceFiles = [
			SourceFile.new(Path.new("Public.cpp"), Path.new("./"), "Library", true, null, []),
			SourceFile.new(Path.new("TestFile1.cpp"), Path.new("./"), null, false, null, []),
			SourceFile.new(Path.new("TestFile2.cpp"), Path.new("./"), null, false, null, []),
			SourceFile.new(Path.new("TestFile3.cpp"), Path.new("./"), null, false, null, []),
		]
		arguments.OptimizationLevel = BuildOptimizationLevel.None
		arguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		arguments.ModuleDependencies = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}
		arguments.LinkDependencies = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]
		arguments.PreprocessorDefinitions = [
			"DEBUG",
			"AWESOME",
		]

		var uut = BuildEngine.new(compiler)
		var result = uut.ExecutePass2(arguments)

		// Verify expected logs
		Assert.ListEqual(
			[
				"INFO: Generate Compile Module Interface Operation: ./Public.cpp",
				"INFO: Generate Compile Operation: ./TestFile1.cpp",
				"INFO: Generate Compile Operation: ./TestFile2.cpp",
				"INFO: Generate Compile Operation: ./TestFile3.cpp",
				"INFO: CoreLink",
				"INFO: Linking target",
				"INFO: Generate Link Operation: ./bin/Library.mock.lib",
			],
			SoupTest.logs)

		// Setup the shared arguments
		var expectedCompileArguments = SharedCompileArguments.new()
		expectedCompileArguments.Standard = LanguageStandard.CPP20
		expectedCompileArguments.Optimize = OptimizationLevel.None
		expectedCompileArguments.ObjectDirectory = Path.new("obj/")
		expectedCompileArguments.SourceRootDirectory = Path.new("C:/source/")
		expectedCompileArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedCompileArguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		expectedCompileArguments.IncludeModules = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}
		expectedCompileArguments.PreprocessorDefinitions = [
			"DEBUG",
			"AWESOME",
		]

		var expectedCompileModuleArguments = ModuleInterfaceUnitCompileArguments.new()
		expectedCompileModuleArguments.ModuleName = "Library"
		expectedCompileModuleArguments.SourceFile = Path.new("Public.cpp")
		expectedCompileModuleArguments.TargetFile = Path.new("obj/Public.mock.obj")
		expectedCompileModuleArguments.IncludeModules = {}
		expectedCompileModuleArguments.ModuleInterfaceTarget = Path.new("bin/Library.mock.bmi")

		expectedCompileArguments.ModuleInterfaceUnits = [
			expectedCompileModuleArguments,
		]

		var expectedTranslationUnit1Arguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnit1Arguments.SourceFile = Path.new("TestFile1.cpp")
		expectedTranslationUnit1Arguments.TargetFile = Path.new("obj/TestFile1.mock.obj")

		var expectedTranslationUnit2Arguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnit2Arguments.SourceFile = Path.new("TestFile2.cpp")
		expectedTranslationUnit2Arguments.TargetFile = Path.new("obj/TestFile2.mock.obj")

		var expectedTranslationUnit3Arguments = TranslationUnitCompileArguments.new()
		expectedTranslationUnit3Arguments.SourceFile = Path.new("TestFile3.cpp")
		expectedTranslationUnit3Arguments.TargetFile = Path.new("obj/TestFile3.mock.obj")

		expectedCompileArguments.TranslationUnits = [
			expectedTranslationUnit1Arguments,
			expectedTranslationUnit2Arguments,
			expectedTranslationUnit3Arguments,
		]

		var expectedLinkArguments = LinkArguments.new()
		expectedLinkArguments.TargetType = LinkTarget.StaticLibrary
		expectedLinkArguments.TargetFile = Path.new("bin/Library.mock.lib")
		expectedLinkArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedLinkArguments.ObjectFiles = [
			Path.new("obj/Public.mock.obj"),
			Path.new("obj/TestFile1.mock.obj"),
			Path.new("obj/TestFile2.mock.obj"),
			Path.new("obj/TestFile3.mock.obj"),
		]

		// Verify expected compiler calls
		Assert.ListEqual(
			[
				expectedCompileArguments,
			],
			compiler.GetCompileRequests())
		Assert.ListEqual(
			[
				expectedLinkArguments,
			],
			compiler.GetLinkRequests())

		// Verify build state
		var expectedBuildOperations = [
			BuildOperation.new(
				"MakeDir [./obj/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./obj/",
				],
				[],
				[
					Path.new("obj/"),
				]),
			BuildOperation.new(
				"MakeDir [./bin/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./bin/",
				],
				[],
				[
					Path.new("bin/"),
				]),
			BuildOperation.new(
				"MockCompileModuleInterface: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("Public.cpp"),
				],
				[
					Path.new("obj/Public.mock.obj"),
					Path.new("bin/Library.mock.bmi"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile1.cpp"),
				],
				[
					Path.new("obj/TestFile1.mock.obj"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile2.cpp"),
				],
				[
					Path.new("obj/TestFile2.mock.obj"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile3.cpp"),
				],
				[
					Path.new("obj/TestFile3.mock.obj"),
				]),
			BuildOperation.new(
				"MockLink: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockLinker.exe"),
				[
					"Arguments",
				],
				[
					Path.new("InputFile.in"),
				],
				[
					Path.new("OutputFile.out"),
				]),
		]

		Assert.ListEqual(
			expectedBuildOperations,
			result.BuildOperations)

		Assert.MapEqual(
			{
				"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
				"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
				"Library": Path.new("C:/target/bin/Library.mock.bmi"),
			},
			result.ModuleDependencies)

		Assert.ListEqual(
			[
				Path.new("C:/target/bin/Library.mock.lib"),
				Path.new("../Other/bin/OtherModule1.mock.a"),
				Path.new("../OtherModule2.mock.a"),
			],
			result.LinkDependencies)

		Assert.ListEqual(
			[],
			result.RuntimeDependencies)

		Assert.Equal(
			null,
			result.TargetFile)
	}

	Pass2_Library_ModuleInterface_WithPartitions() {
		SoupTest.initialize()
		var globalState = SoupTest.globalState

		// Setup dependencies table
		var dependenciesTable = {}
		globalState["Dependencies"] = dependenciesTable
		dependenciesTable["Tool"] = {
			"mwasplund|copy": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/copy.exe"
					}
				}
			},
			"mwasplund|mkdir": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/mkdir.exe"
					}
				}
			}
		}

		// Register the mock compiler
		var compiler = MockCompiler.new()

		// Setup the build arguments
		var arguments = BuildArguments.new()
		arguments.TargetName = "Library"
		arguments.TargetSystem = "Win32"
		arguments.TargetType = BuildTargetType.StaticLibrary
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.BinaryDirectory = Path.new("bin/")
		arguments.SourceFiles = [
			SourceFile.new(
				Path.new("Public.cpp"),
				Path.new("./"),
				"Library",
				true,
				null,
				[
					":TestFile1",
					":TestFile2",
				]),
			SourceFile.new(
				Path.new("TestFile1.cpp"),
				Path.new("./"),
				"Library",
				true,
				"TestFile1",
				[]),
			SourceFile.new(
				Path.new("TestFile2.cpp"),
				Path.new("./"),
				"Library",
				true,
				"TestFile2",
				[
					":TestFile1",
				]),
			SourceFile.new(Path.new("TestFile3.cpp"), Path.new("./"), null, false, null, []),
			SourceFile.new(Path.new("TestFile4.cpp"), Path.new("./"), null, false, null, []),
		]
		arguments.OptimizationLevel = BuildOptimizationLevel.None
		arguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		arguments.ModuleDependencies = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}
		arguments.LinkDependencies = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]
		arguments.PreprocessorDefinitions = [
			"DEBUG",
			"AWESOME",
		]

		var uut = BuildEngine.new(compiler)
		var result = uut.ExecutePass2(arguments)

		// Verify expected logs
		Assert.ListEqual(
			[
				"INFO: Generate Compile Module Interface Operation: ./Public.cpp",
				"INFO: Generate Compile Module Interface Operation: ./TestFile1.cpp",
				"INFO: Generate Compile Module Interface Operation: ./TestFile2.cpp",
				"INFO: Generate Compile Operation: ./TestFile3.cpp",
				"INFO: Generate Compile Operation: ./TestFile4.cpp",
				"INFO: CoreLink",
				"INFO: Linking target",
				"INFO: Generate Link Operation: ./bin/Library.mock.lib",
			],
			SoupTest.logs)

		// Setup the shared arguments
		var expectedCompileArguments = SharedCompileArguments.new()
		expectedCompileArguments.Standard = LanguageStandard.CPP20
		expectedCompileArguments.Optimize = OptimizationLevel.None
		expectedCompileArguments.ObjectDirectory = Path.new("obj/")
		expectedCompileArguments.SourceRootDirectory = Path.new("C:/source/")
		expectedCompileArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedCompileArguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		expectedCompileArguments.IncludeModules = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}
		expectedCompileArguments.PreprocessorDefinitions = [
			"DEBUG",
			"AWESOME",
		]

		var expectedInterfaceUnitArguments = ModuleInterfaceUnitCompileArguments.new()
		expectedInterfaceUnitArguments.ModuleName = "Library"
		expectedInterfaceUnitArguments.SourceFile = Path.new("Public.cpp")
		expectedInterfaceUnitArguments.TargetFile = Path.new("obj/Public.mock.obj")
		expectedInterfaceUnitArguments.IncludeModules = {
			"Library:TestFile1": Path.new("C:/target/obj/Library-TestFile1.mock.bmi"),
			"Library:TestFile2": Path.new("C:/target/obj/Library-TestFile2.mock.bmi"),
		}
		expectedInterfaceUnitArguments.ModuleInterfaceTarget = Path.new("bin/Library.mock.bmi")

		var expectedInterfacePartitionUnit1Arguments = ModuleInterfaceUnitCompileArguments.new()
		expectedInterfacePartitionUnit1Arguments.ModuleName = "Library:TestFile1"
		expectedInterfacePartitionUnit1Arguments.SourceFile = Path.new("TestFile1.cpp")
		expectedInterfacePartitionUnit1Arguments.TargetFile = Path.new("obj/TestFile1.mock.obj")
		expectedInterfacePartitionUnit1Arguments.ModuleInterfaceTarget = Path.new("obj/Library-TestFile1.mock.bmi")

		var expectedInterfacePartitionUnit2Arguments = ModuleInterfaceUnitCompileArguments.new()
		expectedInterfacePartitionUnit2Arguments.ModuleName = "Library:TestFile2"
		expectedInterfacePartitionUnit2Arguments.SourceFile = Path.new("TestFile2.cpp")
		expectedInterfacePartitionUnit2Arguments.TargetFile = Path.new("obj/TestFile2.mock.obj")
		expectedInterfacePartitionUnit2Arguments.IncludeModules = {
			"Library:TestFile1": Path.new("C:/target/obj/Library-TestFile1.mock.bmi"),
		}
		expectedInterfacePartitionUnit2Arguments.ModuleInterfaceTarget = Path.new("obj/Library-TestFile2.mock.bmi")

		expectedCompileArguments.ModuleInterfaceUnits = [
			expectedInterfaceUnitArguments,
			expectedInterfacePartitionUnit1Arguments,
			expectedInterfacePartitionUnit2Arguments
		]

		expectedCompileArguments.TranslationUnits = [
			TranslationUnitCompileArguments.new(
				Path.new("TestFile3.cpp"),
				Path.new("obj/TestFile3.mock.obj"),
				{}),
			TranslationUnitCompileArguments.new(
				Path.new("TestFile4.cpp"),
				Path.new("obj/TestFile4.mock.obj"),
				{}),
		]

		var expectedLinkArguments = LinkArguments.new()
		expectedLinkArguments.TargetType = LinkTarget.StaticLibrary
		expectedLinkArguments.TargetFile = Path.new("bin/Library.mock.lib")
		expectedLinkArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedLinkArguments.ObjectFiles = [
			Path.new("obj/Public.mock.obj"),
			Path.new("obj/TestFile1.mock.obj"),
			Path.new("obj/TestFile2.mock.obj"),
			Path.new("obj/TestFile3.mock.obj"),
			Path.new("obj/TestFile4.mock.obj"),
		]

		// Verify expected compiler calls
		Assert.ListEqual(
			[
				expectedCompileArguments,
			],
			compiler.GetCompileRequests())
		Assert.ListEqual(
			[
				expectedLinkArguments,
			],
			compiler.GetLinkRequests())

		// Verify build state
		var expectedBuildOperations = [
			BuildOperation.new(
				"MakeDir [./obj/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./obj/",
				],
				[],
				[
					Path.new("obj/"),
				]),
			BuildOperation.new(
				"MakeDir [./bin/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./bin/",
				],
				[],
				[
					Path.new("bin/"),
				]),
			BuildOperation.new(
				"MockCompileModuleInterface: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("Public.cpp"),
				],
				[
					Path.new("obj/Public.mock.obj"),
					Path.new("bin/Library.mock.bmi"),
				]),
			BuildOperation.new(
				"MockCompileModuleInterface: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile1.cpp"),
				],
				[
					Path.new("obj/TestFile1.mock.obj"),
					Path.new("obj/Library-TestFile1.mock.bmi"),
				]),
			BuildOperation.new(
				"MockCompileModuleInterface: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile2.cpp"),
				],
				[
					Path.new("obj/TestFile2.mock.obj"),
					Path.new("obj/Library-TestFile2.mock.bmi"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile3.cpp"),
				],
				[
					Path.new("obj/TestFile3.mock.obj"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile4.cpp"),
				],
				[
					Path.new("obj/TestFile4.mock.obj"),
				]),
			BuildOperation.new(
				"MockLink: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockLinker.exe"),
				[
					"Arguments",
				],
				[
					Path.new("InputFile.in"),
				],
				[
					Path.new("OutputFile.out"),
				]),
		]

		Assert.ListEqual(
			expectedBuildOperations,
			result.BuildOperations)

		Assert.MapEqual(
			{
				"Library": Path.new("C:/target/bin/Library.mock.bmi"),
				"Library:TestFile1": Path.new("C:/target/obj/Library-TestFile1.mock.bmi"),
				"Library:TestFile2": Path.new("C:/target/obj/Library-TestFile2.mock.bmi"),
				"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
				"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
			},
			result.ModuleDependencies)

		Assert.ListEqual(
			[
				Path.new("C:/target/bin/Library.mock.lib"),
				Path.new("../Other/bin/OtherModule1.mock.a"),
				Path.new("../OtherModule2.mock.a"),
			],
			result.LinkDependencies)

		Assert.ListEqual(
			[],
			result.RuntimeDependencies)

		Assert.Equal(
			null,
			result.TargetFile)
	}

	Pass2_Library_ModuleInterface_WithPartitions_TransitiveImport() {
		SoupTest.initialize()
		var globalState = SoupTest.globalState

		// Setup dependencies table
		var dependenciesTable = {}
		globalState["Dependencies"] = dependenciesTable
		dependenciesTable["Tool"] = {
			"mwasplund|copy": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/copy.exe"
					}
				}
			},
			"mwasplund|mkdir": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/mkdir.exe"
					}
				}
			}
		}

		// Register the mock compiler
		var compiler = MockCompiler.new()

		// Setup the build arguments
		var arguments = BuildArguments.new()
		arguments.TargetName = "Library"
		arguments.TargetSystem = "Win32"
		arguments.TargetType = BuildTargetType.StaticLibrary
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.BinaryDirectory = Path.new("bin/")
		arguments.SourceFiles = [
			SourceFile.new(
				Path.new("Public.cpp"),
				Path.new("./"),
				"Library",
				true,
				null,
				[
					":TestFile1",
					":TestFile2",
					":TestFile3",
				]),
			SourceFile.new(
				Path.new("TestFile1.cpp"),
				Path.new("./"),
				"Library",
				true,
				"TestFile1",
				[]),
			SourceFile.new(
				Path.new("TestFile2.cpp"),
				Path.new("./"),
				"Library",
				true,
				"TestFile2",
				[
					":TestFile1",
				]),
			SourceFile.new(
				Path.new("TestFile3.cpp"),
				Path.new("./"),
				"Library",
				true,
				"TestFile3",
				[
					":TestFile2",
				]),
			SourceFile.new(Path.new("TestFile4.cpp"), Path.new("./"), null, false, null, []),
		]
		arguments.OptimizationLevel = BuildOptimizationLevel.None
		arguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		arguments.ModuleDependencies = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}
		arguments.LinkDependencies = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]
		arguments.PreprocessorDefinitions = [
			"DEBUG",
			"AWESOME",
		]

		var uut = BuildEngine.new(compiler)
		var result = uut.ExecutePass2(arguments)

		// Verify expected logs
		Assert.ListEqual(
			[
				"INFO: Generate Compile Module Interface Operation: ./Public.cpp",
				"INFO: Generate Compile Module Interface Operation: ./TestFile1.cpp",
				"INFO: Generate Compile Module Interface Operation: ./TestFile2.cpp",
				"INFO: Generate Compile Module Interface Operation: ./TestFile3.cpp",
				"INFO: Generate Compile Operation: ./TestFile4.cpp",
				"INFO: CoreLink",
				"INFO: Linking target",
				"INFO: Generate Link Operation: ./bin/Library.mock.lib",
			],
			SoupTest.logs)

		// Setup the shared arguments
		var expectedCompileArguments = SharedCompileArguments.new()
		expectedCompileArguments.Standard = LanguageStandard.CPP20
		expectedCompileArguments.Optimize = OptimizationLevel.None
		expectedCompileArguments.ObjectDirectory = Path.new("obj/")
		expectedCompileArguments.SourceRootDirectory = Path.new("C:/source/")
		expectedCompileArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedCompileArguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		expectedCompileArguments.IncludeModules = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}
		expectedCompileArguments.PreprocessorDefinitions = [
			"DEBUG",
			"AWESOME",
		]

		var expectedInterfaceUnit = ModuleInterfaceUnitCompileArguments.new()
		expectedInterfaceUnit.ModuleName = "Library"
		expectedInterfaceUnit.SourceFile = Path.new("Public.cpp")
		expectedInterfaceUnit.TargetFile = Path.new("obj/Public.mock.obj")
		expectedInterfaceUnit.IncludeModules = {
			"Library:TestFile1": Path.new("C:/target/obj/Library-TestFile1.mock.bmi"),
			"Library:TestFile2": Path.new("C:/target/obj/Library-TestFile2.mock.bmi"),
			"Library:TestFile3": Path.new("C:/target/obj/Library-TestFile3.mock.bmi")
		}
		expectedInterfaceUnit.ModuleInterfaceTarget = Path.new("bin/Library.mock.bmi")

		var expectedInterfacePartitionUnit1 = ModuleInterfaceUnitCompileArguments.new()
		expectedInterfacePartitionUnit1.ModuleName = "Library:TestFile1"
		expectedInterfacePartitionUnit1.SourceFile = Path.new("TestFile1.cpp")
		expectedInterfacePartitionUnit1.TargetFile = Path.new("obj/TestFile1.mock.obj")
		expectedInterfacePartitionUnit1.IncludeModules = {}
		expectedInterfacePartitionUnit1.ModuleInterfaceTarget = Path.new("obj/Library-TestFile1.mock.bmi")

		var expectedInterfacePartitionUnit2 = ModuleInterfaceUnitCompileArguments.new()
		expectedInterfacePartitionUnit2.ModuleName = "Library:TestFile2"
		expectedInterfacePartitionUnit2.SourceFile = Path.new("TestFile2.cpp")
		expectedInterfacePartitionUnit2.TargetFile = Path.new("obj/TestFile2.mock.obj")
		expectedInterfacePartitionUnit2.IncludeModules = {
			"Library:TestFile1": Path.new("C:/target/obj/Library-TestFile1.mock.bmi")
		}
		expectedInterfacePartitionUnit2.ModuleInterfaceTarget = Path.new("obj/Library-TestFile2.mock.bmi")

		var expectedInterfacePartitionUnit3 = ModuleInterfaceUnitCompileArguments.new()
		expectedInterfacePartitionUnit3.ModuleName = "Library:TestFile3"
		expectedInterfacePartitionUnit3.SourceFile = Path.new("TestFile3.cpp")
		expectedInterfacePartitionUnit3.TargetFile = Path.new("obj/TestFile3.mock.obj")
		expectedInterfacePartitionUnit3.IncludeModules = {
			"Library:TestFile2": Path.new("C:/target/obj/Library-TestFile2.mock.bmi"),
			"Library:TestFile1": Path.new("C:/target/obj/Library-TestFile1.mock.bmi")
		}
		expectedInterfacePartitionUnit3.ModuleInterfaceTarget = Path.new("obj/Library-TestFile3.mock.bmi")

		expectedCompileArguments.ModuleInterfaceUnits = [
			expectedInterfaceUnit,
			expectedInterfacePartitionUnit1,
			expectedInterfacePartitionUnit2,
			expectedInterfacePartitionUnit3
		]

		expectedCompileArguments.TranslationUnits = [
			TranslationUnitCompileArguments.new(
				Path.new("TestFile4.cpp"),
				Path.new("obj/TestFile4.mock.obj"),
				{})
		]

		var expectedLinkArguments = LinkArguments.new()
		expectedLinkArguments.TargetType = LinkTarget.StaticLibrary
		expectedLinkArguments.TargetFile = Path.new("bin/Library.mock.lib")
		expectedLinkArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedLinkArguments.ObjectFiles = [
			Path.new("obj/Public.mock.obj"),
			Path.new("obj/TestFile1.mock.obj"),
			Path.new("obj/TestFile2.mock.obj"),
			Path.new("obj/TestFile3.mock.obj"),
			Path.new("obj/TestFile4.mock.obj"),
		]

		// Verify expected compiler calls
		Assert.ListEqual(
			[
				expectedCompileArguments,
			],
			compiler.GetCompileRequests())
		Assert.ListEqual(
			[
				expectedLinkArguments,
			],
			compiler.GetLinkRequests())

		// Verify build state
		var expectedBuildOperations = [
			BuildOperation.new(
				"MakeDir [./obj/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./obj/",
				],
				[],
				[
					Path.new("obj/"),
				]),
			BuildOperation.new(
				"MakeDir [./bin/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./bin/",
				],
				[],
				[
					Path.new("bin/"),
				]),
			BuildOperation.new(
				"MockCompileModuleInterface: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("Public.cpp"),
				],
				[
					Path.new("obj/Public.mock.obj"),
					Path.new("bin/Library.mock.bmi"),
				]),
			BuildOperation.new(
				"MockCompileModuleInterface: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile1.cpp"),
				],
				[
					Path.new("obj/TestFile1.mock.obj"),
					Path.new("obj/Library-TestFile1.mock.bmi"),
				]),
			BuildOperation.new(
				"MockCompileModuleInterface: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile2.cpp"),
				],
				[
					Path.new("obj/TestFile2.mock.obj"),
					Path.new("obj/Library-TestFile2.mock.bmi"),
				]),
			BuildOperation.new(
				"MockCompileModuleInterface: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile3.cpp"),
				],
				[
					Path.new("obj/TestFile3.mock.obj"),
					Path.new("obj/Library-TestFile3.mock.bmi"),
				]),
			BuildOperation.new(
				"MockCompile: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("TestFile4.cpp"),
				],
				[
					Path.new("obj/TestFile4.mock.obj"),
				]),
			BuildOperation.new(
				"MockLink: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockLinker.exe"),
				[
					"Arguments",
				],
				[
					Path.new("InputFile.in"),
				],
				[
					Path.new("OutputFile.out"),
				]),
		]

		Assert.ListEqual(
			expectedBuildOperations,
			result.BuildOperations)

		Assert.MapEqual(
			{
				"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
				"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
				"Library:TestFile1": Path.new("C:/target/obj/Library-TestFile1.mock.bmi"),
				"Library:TestFile2": Path.new("C:/target/obj/Library-TestFile2.mock.bmi"),
				"Library:TestFile3": Path.new("C:/target/obj/Library-TestFile3.mock.bmi"),
				"Library": Path.new("C:/target/bin/Library.mock.bmi"),
			},
			result.ModuleDependencies)

		Assert.ListEqual(
			[
				Path.new("C:/target/bin/Library.mock.lib"),
				Path.new("../Other/bin/OtherModule1.mock.a"),
				Path.new("../OtherModule2.mock.a"),
			],
			result.LinkDependencies)

		Assert.ListEqual(
			[],
			result.RuntimeDependencies)

		Assert.Equal(
			null,
			result.TargetFile)
	}

	Pass2_Library_ModuleInterfaceNoSource() {
		SoupTest.initialize()
		var globalState = SoupTest.globalState

		// Setup dependencies table
		var dependenciesTable = {}
		globalState["Dependencies"] = dependenciesTable
		dependenciesTable["Tool"] = {
			"mwasplund|copy": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/copy.exe"
					}
				}
			},
			"mwasplund|mkdir": {
				"SharedState": {
					"Build": {
						"RunExecutable": "/TARGET/mkdir.exe"
					}
				}
			}
		}

		// Register the mock compiler
		var compiler = MockCompiler.new()

		// Setup the build arguments
		var arguments = BuildArguments.new()
		arguments.TargetName = "Library"
		arguments.TargetSystem = "Win32"
		arguments.TargetType = BuildTargetType.StaticLibrary
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.BinaryDirectory = Path.new("bin/")
		arguments.SourceFiles = [
			SourceFile.new(Path.new("Public.cpp"), Path.new("./"), "Library", true, null, []),
		]
		arguments.OptimizationLevel = BuildOptimizationLevel.Size
		arguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		arguments.ModuleDependencies = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}
		arguments.LinkDependencies = [
			Path.new("../Other/bin/OtherModule1.mock.a"),
			Path.new("../OtherModule2.mock.a"),
		]

		var uut = BuildEngine.new(compiler)
		var result = uut.ExecutePass2(arguments)

		// Verify expected logs
		Assert.ListEqual(
			[
				"INFO: Generate Compile Module Interface Operation: ./Public.cpp",
				"INFO: CoreLink",
				"INFO: Linking target",
				"INFO: Generate Link Operation: ./bin/Library.mock.lib",
			],
			SoupTest.logs)

		// Setup the shared arguments
		var expectedCompileArguments = SharedCompileArguments.new()
		expectedCompileArguments.Standard = LanguageStandard.CPP20
		expectedCompileArguments.Optimize = OptimizationLevel.Size
		expectedCompileArguments.ObjectDirectory = Path.new("obj/")
		expectedCompileArguments.SourceRootDirectory = Path.new("C:/source/")
		expectedCompileArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedCompileArguments.IncludeDirectories = [
			Path.new("Folder"),
			Path.new("AnotherFolder/Sub"),
		]
		expectedCompileArguments.IncludeModules = {
			"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
			"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
		}

		var expectedCompileModuleArguments = ModuleInterfaceUnitCompileArguments.new()
		expectedCompileModuleArguments.ModuleName = "Library"
		expectedCompileModuleArguments.SourceFile = Path.new("Public.cpp")
		expectedCompileModuleArguments.TargetFile = Path.new("obj/Public.mock.obj")
		expectedCompileModuleArguments.IncludeModules = {}
		expectedCompileModuleArguments.ModuleInterfaceTarget = Path.new("bin/Library.mock.bmi")

		expectedCompileArguments.ModuleInterfaceUnits = [
			expectedCompileModuleArguments,
		]

		var expectedLinkArguments = LinkArguments.new()
		expectedLinkArguments.TargetType = LinkTarget.StaticLibrary
		expectedLinkArguments.TargetFile = Path.new("bin/Library.mock.lib")
		expectedLinkArguments.TargetRootDirectory = Path.new("C:/target/")
		expectedLinkArguments.ObjectFiles = [
			Path.new("obj/Public.mock.obj"),
		]

		// Verify expected compiler calls
		Assert.ListEqual(
			[
				expectedCompileArguments,
			],
			compiler.GetCompileRequests())
		Assert.ListEqual(
			[
				expectedLinkArguments,
			],
			compiler.GetLinkRequests())

		// Verify build state
		var expectedBuildOperations = [
			BuildOperation.new(
				"MakeDir [./obj/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./obj/",
				],
				[],
				[
					Path.new("obj/"),
				]),
			BuildOperation.new(
				"MakeDir [./bin/]",
				Path.new("C:/target/"),
				Path.new("/TARGET/mkdir.exe"),
				[
					"./bin/",
				],
				[],
				[
					Path.new("bin/"),
				]),
			BuildOperation.new(
				"MockCompileModuleInterface: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockCompiler.exe"),
				[
					"Arguments",
				],
				[
					Path.new("Public.cpp"),
				],
				[
					Path.new("obj/Public.mock.obj"),
					Path.new("bin/Library.mock.bmi"),
				]),
			BuildOperation.new(
				"MockLink: 1",
				Path.new("MockWorkingDirectory"),
				Path.new("MockLinker.exe"),
				[
					"Arguments",
				],
				[
					Path.new("InputFile.in"),
				],
				[
					Path.new("OutputFile.out"),
				]),
		]

		Assert.ListEqual(
			expectedBuildOperations,
			result.BuildOperations)

		Assert.MapEqual(
			{
				"OtherModule1": Path.new("../Other/bin/OtherModule1.mock.bmi"),
				"OtherModule2": Path.new("../OtherModule2.mock.bmi"),
				"Library": Path.new("C:/target/bin/Library.mock.bmi"),
			},
			result.ModuleDependencies)

		Assert.ListEqual(
			[
				Path.new("C:/target/bin/Library.mock.lib"),
				Path.new("../Other/bin/OtherModule1.mock.a"),
				Path.new("../OtherModule2.mock.a"),
			],
			result.LinkDependencies)

		Assert.ListEqual(
			[],
			result.RuntimeDependencies)

		Assert.Equal(
			null,
			result.TargetFile)
	}

	Pass1_WrapperKeepsApprovedProcesses() {
		SoupTest.initialize()
		SoupTest.globalState["Dependencies"] = {
			"Tool": {
				"mwasplund|parse-modules": {
					"SharedState": {
						"Build": {
							"RunExecutable": "/TARGET/parse-modules.exe"
						}
					}
				}
			}
		}

		var arguments = BuildArguments.new()
		arguments.LanguageStandard = LanguageStandard.CPP20
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("obj/")
		arguments.SourceFiles = [
			SourceFile.new(Path.new("TestFile.cpp"), Path.new("./"), null, false, null, []),
		]

		var uut = BuildEngine.new(ApprovedScanCompiler.new())
		var result = uut.ExecutePass1(arguments)

		Assert.Equal(2, result.count)

		Assert.Equal("Scan Approved", result[0].Title)
		var approvedProcesses = ApprovedOperation.GetApprovedProcesses(result[0])
		Assert.Equal(1, approvedProcesses.count)
		Assert.MapEqual(
			{ "Name": "helper.exe", "Reason": "The scanner leaves it." },
			approvedProcesses[0])

		Assert.Equal("Scan Plain", result[1].Title)
		Assert.Equal(0, ApprovedOperation.GetApprovedProcesses(result[1]).count)
	}
}
