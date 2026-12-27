// <copyright file="msvc-compiler-unit-tests.wren" company="Soup">
// Copyright (c) Soup. All rights reserved.
// </copyright>

import "soup|build-utils:./path" for Path
import "soup|build-utils:./build-operation" for BuildOperation
import "soup|cpp-compiler:./approved-operation" for ApprovedOperation
import "../../test/assert" for Assert
import "../msvc/msvc-compiler" for MSVCCompiler
import "../core/link-arguments" for LinkArguments, LinkTarget
import "../core/compile-arguments" for ModuleInterfaceUnitCompileArguments, LanguageStandard, OptimizationLevel,  SharedCompileArguments, ResourceCompileArguments, TranslationUnitCompileArguments

class MSVCCompilerUnitTests {
	construct new() {
	}

	RunTests() {
		System.print("MSVCCompilerUnitTests.Initialize()")
		this.Initialize()
		System.print("MSVCCompilerUnitTests.ScanDependencies_Simple()")
		this.ScanDependencies_Simple()
		System.print("MSVCCompilerUnitTests.Compile_Simple()")
		this.Compile_Simple()
		System.print("MSVCCompilerUnitTests.Compile_Module_Partition()")
		this.Compile_Module_Partition()
		System.print("MSVCCompilerUnitTests.Compile_Module_Interface()")
		this.Compile_Module_Interface()
		System.print("MSVCCompilerUnitTests.Compile_Module_PartitionInterfaceAndImplementation()")
		this.Compile_Module_PartitionInterfaceAndImplementation()
		System.print("MSVCCompilerUnitTests.Compile_Resource()")
		this.Compile_Resource()
		System.print("MSVCCompilerUnitTests.LinkStaticLibrary_Simple()")
		this.LinkStaticLibrary_Simple()
		System.print("MSVCCompilerUnitTests.LinkExecutable_Simple()")
		this.LinkExecutable_Simple()
		System.print("MSVCCompilerUnitTests.LinkWindowsApplication_Simple()")
		this.LinkWindowsApplication_Simple()
		System.print("MSVCCompilerUnitTests.GetApprovedProcesses()")
		this.GetApprovedProcesses()
		System.print("MSVCCompilerUnitTests.Compile_OnlyCompilerIsApproved()")
		this.Compile_OnlyCompilerIsApproved()
		System.print("MSVCCompilerUnitTests.Link_OnlyLinkerIsApproved()")
		this.Link_OnlyLinkerIsApproved()
	}

	// [Fact]
	Initialize() {
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))
		Assert.Equal("MSVC", uut.Name)
		Assert.Equal("obj", uut.ObjectFileExtension)
		Assert.Equal("ifc", uut.ModuleFileExtension)
		Assert.Equal(Path.new("Test.lib"), uut.CreateStaticLibraryFileName("Test"))
		Assert.Equal("dll", uut.DynamicLibraryFileExtension)
		Assert.Equal("res", uut.ResourceFileExtension)
	}

	// [Fact]
	ScanDependencies_Simple(){
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = SharedCompileArguments.new()
		arguments.Standard = LanguageStandard.CPP11
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("ObjectDir/")

		var translationUnitArguments = TranslationUnitCompileArguments.new()
		translationUnitArguments.SourceFile = Path.new("File.cpp")
		translationUnitArguments.TargetFile = Path.new("obj/File.o")

		arguments.TranslationUnits = [
			translationUnitArguments,
		]

		var result = uut.CreateScanDependenciesOperations(arguments)

		// Verify result
		var expected = [
			ApprovedOperation.new(
				"./File.cpp",
				Path.new("C:/source/"),
				Path.new("C:/bin/mock.cl.exe"),
				[
					"/nologo",
					"/scanDependencies-",
					"/std:c++11",
					"/D_UNICODE",
					"/DUNICODE",
					"/c",
					"./File.cpp",
					"/Fo\"C:/target/obj/File.o\"",
				],
				[
					Path.new("File.cpp"),
				],
				[
				],
				MSVCCompiler.GetApprovedProcesses("cl.exe")),
		]

		Assert.ListEqual(expected, result)
	}

	// [Fact]
	Compile_Simple(){
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = SharedCompileArguments.new()
		arguments.Standard = LanguageStandard.CPP11
		arguments.Optimize = OptimizationLevel.None
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("ObjectDir/")

		var translationUnitArguments = TranslationUnitCompileArguments.new()
		translationUnitArguments.SourceFile = Path.new("File.cpp")
		translationUnitArguments.TargetFile = Path.new("obj/File.obj")

		arguments.TranslationUnits = [
			translationUnitArguments,
		]

		var result = uut.CreateCompileOperations(arguments)

		// Verify result
		var expected = [
			BuildOperation.new(
				"WriteFile [./ObjectDir/SharedCompileArguments.rsp]",
				Path.new("C:/target/"),
				Path.new("./writefile.exe"),
				[
					"./ObjectDir/SharedCompileArguments.rsp",
					"/nologo /TP /FC /permissive- /Zc:__cplusplus /Zc:externConstexpr /Zc:inline /Zc:throwingNew /W4 /std:c++11 /Od /D_UNICODE /DUNICODE /X /RTC1 /EHsc /MT /bigobj /c",
				],
				[],
				[
					Path.new("./ObjectDir/SharedCompileArguments.rsp"),
				]),
			ApprovedOperation.new(
				"./File.cpp",
				Path.new("C:/source/"),
				Path.new("C:/bin/mock.cl.exe"),
				[
					"@C:/target/ObjectDir/SharedCompileArguments.rsp",
					"./File.cpp",
					"/Fo\"C:/target/obj/File.obj\"",
				],
				[
					Path.new("File.cpp"),
					Path.new("C:/target/ObjectDir/SharedCompileArguments.rsp"),
				],
				[
					Path.new("C:/target/obj/File.obj"),
				],
				MSVCCompiler.GetApprovedProcesses("cl.exe")),
		]

		Assert.ListEqual(expected, result)
	}

	// [Fact]
	Compile_Module_Partition() {
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = SharedCompileArguments.new()
		arguments.Standard = LanguageStandard.CPP11
		arguments.Optimize = OptimizationLevel.None
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("ObjectDir/")
		arguments.IncludeDirectories = [
			Path.new("Includes"),
		]
		arguments.IncludeModules = {
			"Module": Path.new("Module.pcm"),
		}
		arguments.PreprocessorDefinitions = [
			"DEBUG",
		]
		arguments.ModuleInterfaceUnits = [
			ModuleInterfaceUnitCompileArguments.new(
				Path.new("File.cpp"),
				Path.new("obj/File.obj"),
				{
					"Other": Path.new("obj/Other.pcm"),
				},
				"Module1:File",
				Path.new("obj/File.pcm")),
		]

		var result = uut.CreateCompileOperations(arguments)

		// Verify result
		var expected = [
			BuildOperation.new(
				"WriteFile [./ObjectDir/SharedCompileArguments.rsp]",
				Path.new("C:/target/"),
				Path.new("./writefile.exe"),
				[
					"./ObjectDir/SharedCompileArguments.rsp",
					"/nologo /TP /FC /permissive- /Zc:__cplusplus /Zc:externConstexpr /Zc:inline /Zc:throwingNew /W4 /std:c++11 /Od /I\"./Includes\" /DDEBUG /D_UNICODE /DUNICODE /X /RTC1 /EHsc /MT /reference ./Module.pcm /bigobj /c",
				],
				[],
				[
					Path.new("./ObjectDir/SharedCompileArguments.rsp"),
				]),
			ApprovedOperation.new(
				"./File.cpp",
				Path.new("C:/source/"),
				Path.new("C:/bin/mock.cl.exe"),
				[
					"@C:/target/ObjectDir/SharedCompileArguments.rsp",
					"/reference",
					"./obj/Other.pcm",
					"./File.cpp",
					"/Fo\"C:/target/obj/File.obj\"",
					"/interface",
					"/ifcOutput",
					"C:/target/obj/File.pcm",
				],
				[
					Path.new("Module.pcm"),
					Path.new("File.cpp"),
					Path.new("C:/target/ObjectDir/SharedCompileArguments.rsp"),
					Path.new("obj/Other.pcm"),
				],
				[
					Path.new("C:/target/obj/File.obj"),
					Path.new("C:/target/obj/File.pcm"),
				],
				MSVCCompiler.GetApprovedProcesses("cl.exe")),
		]

		Assert.ListEqual(expected, result)
	}

	// [Fact]
	Compile_Module_Interface() {
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = SharedCompileArguments.new()
		arguments.Standard = LanguageStandard.CPP11
		arguments.Optimize = OptimizationLevel.None
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("ObjectDir/")
		arguments.IncludeDirectories = [
			Path.new("Includes"),
		]
		arguments.IncludeModules = {
			"Module": Path.new("Module.pcm"),
		}
		arguments.PreprocessorDefinitions = [
			"DEBUG",
		]

		arguments.ModuleInterfaceUnits = [
			ModuleInterfaceUnitCompileArguments.new(
				Path.new("File.cpp"),
				Path.new("obj/File.obj"),
				{
					"Other": Path.new("obj/Other.pcm")
				},
				"Module1",
				Path.new("obj/File.pcm")),
		]

		var result = uut.CreateCompileOperations(arguments)

		// Verify result
		var expected = [
			BuildOperation.new(
				"WriteFile [./ObjectDir/SharedCompileArguments.rsp]",
				Path.new("C:/target/"),
				Path.new("./writefile.exe"),
				[
					"./ObjectDir/SharedCompileArguments.rsp",
					"/nologo /TP /FC /permissive- /Zc:__cplusplus /Zc:externConstexpr /Zc:inline /Zc:throwingNew /W4 /std:c++11 /Od /I\"./Includes\" /DDEBUG /D_UNICODE /DUNICODE /X /RTC1 /EHsc /MT /reference ./Module.pcm /bigobj /c",
				],
				[],
				[
					Path.new("./ObjectDir/SharedCompileArguments.rsp"),
				]),
			ApprovedOperation.new(
				"./File.cpp",
				Path.new("C:/source/"),
				Path.new("C:/bin/mock.cl.exe"),
				[
					"@C:/target/ObjectDir/SharedCompileArguments.rsp",
					"/reference",
					"./obj/Other.pcm",
					"./File.cpp",
					"/Fo\"C:/target/obj/File.obj\"",
					"/interface",
					"/ifcOutput",
					"C:/target/obj/File.pcm",
				],
				[
					Path.new("Module.pcm"),
					Path.new("File.cpp"),
					Path.new("C:/target/ObjectDir/SharedCompileArguments.rsp"),
					Path.new("obj/Other.pcm"),
				],
				[
					Path.new("C:/target/obj/File.obj"),
					Path.new("C:/target/obj/File.pcm"),
				],
				MSVCCompiler.GetApprovedProcesses("cl.exe")),
		]

		Assert.ListEqual(expected, result)
	}

	// [Fact]
	Compile_Module_PartitionInterfaceAndImplementation() {
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = SharedCompileArguments.new()
		arguments.Standard = LanguageStandard.CPP11
		arguments.Optimize = OptimizationLevel.None
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("ObjectDir/")
		arguments.IncludeDirectories = [
			Path.new("Includes"),
		]
		arguments.IncludeModules = {
			"Module": Path.new("Module.pcm"),
		}
		arguments.PreprocessorDefinitions = [
			"DEBUG",
		]
		arguments.ModuleInterfaceUnits = [
			ModuleInterfaceUnitCompileArguments.new(
				Path.new("File1.cpp"),
				Path.new("obj/File1.obj"),
				{
					"Other1": Path.new("obj/Other1.pcm")
				},
				"Module1:File1",
				Path.new("obj/File1.pcm")),
			ModuleInterfaceUnitCompileArguments.new(
				Path.new("File2.cpp"),
				Path.new("obj/File2.obj"),
				{
					"Other2": Path.new("obj/Other2.pcm")
				},
				"Module1",
				Path.new("obj/File2.pcm")),
		]
		arguments.TranslationUnits = [
			TranslationUnitCompileArguments.new(
				Path.new("File3.cpp"),
				Path.new("obj/File3.obj"),
				{
					"Other3": Path.new("obj/Other3.pcm")
				})
		]

		var result = uut.CreateCompileOperations(arguments)

		// Verify result
		var expected = [
			BuildOperation.new(
				"WriteFile [./ObjectDir/SharedCompileArguments.rsp]",
				Path.new("C:/target/"),
				Path.new("./writefile.exe"),
				[
					"./ObjectDir/SharedCompileArguments.rsp",
					"/nologo /TP /FC /permissive- /Zc:__cplusplus /Zc:externConstexpr /Zc:inline /Zc:throwingNew /W4 /std:c++11 /Od /I\"./Includes\" /DDEBUG /D_UNICODE /DUNICODE /X /RTC1 /EHsc /MT /reference ./Module.pcm /bigobj /c",
				],
				[],
				[
					Path.new("./ObjectDir/SharedCompileArguments.rsp"),
				]),
			ApprovedOperation.new(
				"./File1.cpp",
				Path.new("C:/source/"),
				Path.new("C:/bin/mock.cl.exe"),
				[
					"@C:/target/ObjectDir/SharedCompileArguments.rsp",
					"/reference",
					"./obj/Other1.pcm",
					"./File1.cpp",
					"/Fo\"C:/target/obj/File1.obj\"",
					"/interface",
					"/ifcOutput",
					"C:/target/obj/File1.pcm",
				],
				[
					Path.new("Module.pcm"),
					Path.new("File1.cpp"),
					Path.new("C:/target/ObjectDir/SharedCompileArguments.rsp"),
					Path.new("obj/Other1.pcm"),
				],
				[
					Path.new("C:/target/obj/File1.obj"),
					Path.new("C:/target/obj/File1.pcm"),
				],
				MSVCCompiler.GetApprovedProcesses("cl.exe")),
			ApprovedOperation.new(
				"./File2.cpp",
				Path.new("C:/source/"),
				Path.new("C:/bin/mock.cl.exe"),
				[
					"@C:/target/ObjectDir/SharedCompileArguments.rsp",
					"/reference",
					"./obj/Other2.pcm",
					"./File2.cpp",
					"/Fo\"C:/target/obj/File2.obj\"",
					"/interface",
					"/ifcOutput",
					"C:/target/obj/File2.pcm",
				],
				[
					Path.new("Module.pcm"),
					Path.new("File2.cpp"),
					Path.new("C:/target/ObjectDir/SharedCompileArguments.rsp"),
					Path.new("obj/Other2.pcm"),
				],
				[
					Path.new("C:/target/obj/File2.obj"),
					Path.new("C:/target/obj/File2.pcm"),
				],
				MSVCCompiler.GetApprovedProcesses("cl.exe")),
			ApprovedOperation.new(
				"./File3.cpp",
				Path.new("C:/source/"),
				Path.new("C:/bin/mock.cl.exe"),
				[
					"@C:/target/ObjectDir/SharedCompileArguments.rsp",
					"/reference",
					"./obj/Other3.pcm",
					"/reference",
					"C:/target/obj/File2.pcm",
					"/reference",
					"C:/target/obj/File1.pcm",
					"./File3.cpp",
					"/Fo\"C:/target/obj/File3.obj\"",
				],
				[
					Path.new("Module.pcm"),
					Path.new("File3.cpp"),
					Path.new("C:/target/ObjectDir/SharedCompileArguments.rsp"),
					Path.new("obj/Other3.pcm"),
					Path.new("C:/target/obj/File2.pcm"),
					Path.new("C:/target/obj/File1.pcm"),
				],
				[
					Path.new("C:/target/obj/File3.obj"),
				],
				MSVCCompiler.GetApprovedProcesses("cl.exe")),
		]

		Assert.ListEqual(expected, result)
	}

	// [Fact]
	Compile_Resource() {
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = SharedCompileArguments.new()
		arguments.Standard = LanguageStandard.CPP11
		arguments.Optimize = OptimizationLevel.None
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("ObjectDir/")
		arguments.IncludeDirectories = [
			Path.new("Includes"),
		]
		arguments.IncludeModules = {
			"Module": Path.new("Module.pcm"),
		}
		arguments.PreprocessorDefinitions = [
			"DEBUG"
		]
		arguments.ResourceFile = ResourceCompileArguments.new(
			Path.new("Resources.rc"),
			Path.new("obj/Resources.res"))

		var result = uut.CreateCompileOperations(arguments)

		// Verify result
		var expected = [
			BuildOperation.new(
				"WriteFile [./ObjectDir/SharedCompileArguments.rsp]",
				Path.new("C:/target/"),
				Path.new("./writefile.exe"),
				[
					"./ObjectDir/SharedCompileArguments.rsp",
					"/nologo /TP /FC /permissive- /Zc:__cplusplus /Zc:externConstexpr /Zc:inline /Zc:throwingNew /W4 /std:c++11 /Od /I\"./Includes\" /DDEBUG /D_UNICODE /DUNICODE /X /RTC1 /EHsc /MT /reference ./Module.pcm /bigobj /c",
				],
				[],
				[
					Path.new("./ObjectDir/SharedCompileArguments.rsp"),
				]),
			BuildOperation.new(
				"./Resources.rc",
				Path.new("C:/source/"),
				Path.new("C:/bin/mock.rc.exe"),
				[
					"/nologo",
					"/D_UNICODE",
					"/DUNICODE",
					"/l\"0x0409\"",
					"/I\"./Includes\"",
					"/Fo\"C:/target/obj/Resources.res\"",
					"./Resources.rc",
				],
				[
					Path.new("Module.pcm"),
					Path.new("Resources.rc"),
					Path.new("C:/target/fake_file"),
				],
				[
					Path.new("C:/target/obj/Resources.res"),
				]),
		]

		Assert.ListEqual(expected, result)
	}

	// [Fact]
	LinkStaticLibrary_Simple() {
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = LinkArguments.new()
		arguments.TargetType = LinkTarget.StaticLibrary
		arguments.TargetArchitecture = "x64"
		arguments.TargetFile = Path.new("Library.mock.a")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectFiles = [
			Path.new("File.mock.obj"),
		]

		var result = uut.CreateLinkOperation(arguments)

		// Verify result
		var expected = ApprovedOperation.new(
			"./Library.mock.a",
			Path.new("C:/target/"),
			Path.new("C:/bin/mock.lib.exe"),
			[
				"/nologo",
				"/INCREMENTAL:NO",
				"/machine:X64",
				"/out:\"./Library.mock.a\"",
				"./File.mock.obj",
			],
			[
				Path.new("File.mock.obj"),
			],
			[
				Path.new("C:/target/Library.mock.a"),
			],
			[])

		Assert.Equal(expected, result)
	}

	// [Fact]
	LinkExecutable_Simple() {
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = LinkArguments.new()
		arguments.TargetType = LinkTarget.Executable
		arguments.TargetArchitecture = "x64"
		arguments.TargetFile = Path.new("Something.exe")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectFiles = [
			Path.new("File.mock.obj"),
		]
		arguments.LibraryFiles = [
			Path.new("Library.mock.a"),
		]

		var result = uut.CreateLinkOperation(arguments)

		// Verify result
		var expected = ApprovedOperation.new(
			"./Something.exe",
			Path.new("C:/target/"),
			Path.new("C:/bin/mock.link.exe"),
			[
				"/nologo",
				"/INCREMENTAL:NO",
				"/subsystem:console",
				"/machine:X64",
				"/out:\"./Something.exe\"",
				"./Library.mock.a",
				"./File.mock.obj",
			],
			[
				Path.new("Library.mock.a"),
				Path.new("File.mock.obj"),
			],
			[
				Path.new("C:/target/Something.exe"),
			],
			MSVCCompiler.GetApprovedProcesses("link.exe"))

		Assert.Equal(expected, result)
	}

	// [Fact]
	LinkWindowsApplication_Simple() {
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = LinkArguments.new()
		arguments.TargetType = LinkTarget.WindowsApplication
		arguments.TargetArchitecture = "x64"
		arguments.TargetFile = Path.new("Something.exe")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectFiles = [
			Path.new("File.mock.obj"),
		]
		arguments.LibraryFiles = [
			Path.new("Library.mock.a"),
		]

		var result = uut.CreateLinkOperation(arguments)

		// Verify result
		var expected = ApprovedOperation.new(
			"./Something.exe",
			Path.new("C:/target/"),
			Path.new("C:/bin/mock.link.exe"),
			[
				"/nologo",
				"/INCREMENTAL:NO",
				"/subsystem:windows",
				"/machine:X64",
				"/out:\"./Something.exe\"",
				"./Library.mock.a",
				"./File.mock.obj",
			],
			[
				Path.new("Library.mock.a"),
				Path.new("File.mock.obj"),
			],
			[
				Path.new("C:/target/Something.exe"),
			],
			MSVCCompiler.GetApprovedProcesses("link.exe"))

		Assert.Equal(expected, result)
	}

	// [Fact]
	GetApprovedProcesses() {
		var result = MSVCCompiler.GetApprovedProcesses("cl.exe")

		Assert.Equal(1, result.count)
		Assert.MapEqual(
			{
				"Name": "vctip.exe",
				"Reason": "MSVC cl.exe starts it and exits without waiting for it. Turning off the Visual Studio telemetry setting does not prevent it.",
			},
			result[0])
	}

	// [Fact]
	Compile_OnlyCompilerIsApproved() {
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = SharedCompileArguments.new()
		arguments.Standard = LanguageStandard.CPP11
		arguments.Optimize = OptimizationLevel.None
		arguments.SourceRootDirectory = Path.new("C:/source/")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectDirectory = Path.new("ObjectDir/")
		arguments.ResourceFile = ResourceCompileArguments.new(
			Path.new("Resources.rc"),
			Path.new("obj/Resources.res"))

		var moduleUnitArguments = ModuleInterfaceUnitCompileArguments.new()
		moduleUnitArguments.ModuleName = "Module"
		moduleUnitArguments.SourceFile = Path.new("Module.cpp")
		moduleUnitArguments.TargetFile = Path.new("obj/Module.obj")
		moduleUnitArguments.ModuleInterfaceTarget = Path.new("obj/Module.ifc")
		arguments.ModuleInterfaceUnits = [
			moduleUnitArguments,
		]

		var translationUnitArguments = TranslationUnitCompileArguments.new()
		translationUnitArguments.SourceFile = Path.new("File.cpp")
		translationUnitArguments.TargetFile = Path.new("obj/File.obj")
		arguments.TranslationUnits = [
			translationUnitArguments,
		]

		var assemblyUnitArguments = TranslationUnitCompileArguments.new()
		assemblyUnitArguments.SourceFile = Path.new("File.asm")
		assemblyUnitArguments.TargetFile = Path.new("obj/File.asm.obj")
		arguments.AssemblyUnits = [
			assemblyUnitArguments,
		]

		var result = uut.CreateCompileOperations(arguments)

		Assert.ListEqual(
			[
				"./writefile.exe: ",
				"C:/bin/mock.rc.exe: ",
				"C:/bin/mock.cl.exe: vctip.exe",
				"C:/bin/mock.cl.exe: vctip.exe",
				"C:/bin/mock.ml.exe: ",
			],
			result.map {|operation| this.DescribeApproved(operation) }.toList)
	}

	// [Fact]
	Link_OnlyLinkerIsApproved() {
		var uut = MSVCCompiler.new(
			Path.new("C:/bin/mock.cl.exe"),
			Path.new("C:/bin/mock.link.exe"),
			Path.new("C:/bin/mock.lib.exe"),
			Path.new("C:/bin/mock.rc.exe"),
			Path.new("C:/bin/mock.ml.exe"))

		var arguments = LinkArguments.new()
		arguments.TargetArchitecture = "x64"
		arguments.TargetFile = Path.new("Target.out")
		arguments.ImplementationFile = Path.new("Target.lib")
		arguments.TargetRootDirectory = Path.new("C:/target/")
		arguments.ObjectFiles = [
			Path.new("File.mock.obj"),
		]

		var result = []
		for (targetType in [
			LinkTarget.StaticLibrary,
			LinkTarget.DynamicLibrary,
			LinkTarget.Executable,
			LinkTarget.WindowsApplication,
		]) {
			arguments.TargetType = targetType
			result.add(this.DescribeApproved(uut.CreateLinkOperation(arguments)))
		}

		Assert.ListEqual(
			[
				"C:/bin/mock.lib.exe: ",
				"C:/bin/mock.link.exe: vctip.exe",
				"C:/bin/mock.link.exe: vctip.exe",
				"C:/bin/mock.link.exe: vctip.exe",
			],
			result)
	}

	// The equality of a plain build operation does not look at approvals, so check them by name
	DescribeApproved(operation) {
		var names = ApprovedOperation.GetApprovedProcesses(operation).map {|value| value["Name"] }
		return "%(operation.Executable): %(names.join(","))"
	}
}
