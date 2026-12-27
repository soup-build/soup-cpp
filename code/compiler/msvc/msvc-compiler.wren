// <copyright file="msvc-compiler.wren" company="Soup">
// Copyright (c) Soup. All rights reserved.
// </copyright>

import "soup|cpp-compiler:./approved-operation" for ApprovedOperation
import "soup|cpp-compiler:./i-compiler" for ICompiler
import "soup|cpp-compiler:./link-arguments" for LinkTarget
import "soup|build-utils:./build-operation" for BuildOperation
import "soup|build-utils:./shared-operations" for SharedOperations
import "soup|build-utils:./path" for Path
import "./msvc-argument-builder" for MSVCArgumentBuilder

/// <summary>
/// The MSVC compiler implementation
/// </summary>
class MSVCCompiler is ICompiler {
	construct new(
		compilerExecutable,
		linkerExecutable,
		libraryExecutable,
		rcExecutable,
		mlExecutable) {
		_compilerExecutable = compilerExecutable
		_scannerExecutable = compilerExecutable
		_linkerExecutable = linkerExecutable
		_libraryExecutable = libraryExecutable
		_rcExecutable = rcExecutable
		_mlExecutable = mlExecutable
	}

	/// <summary>
	/// Gets the unique name for the compiler
	/// </summary>
	Name { "MSVC" }

	/// <summary>
	/// Gets the object file extension for the compiler
	/// </summary>
	ObjectFileExtension { "obj" }

	/// <summary>
	/// Gets the module file extension for the compiler
	/// </summary>
	ModuleFileExtension { "ifc" }

	/// <summary>
	/// Gets the static library file extension for the compiler
	/// TODO: This is platform specific
	/// </summary>
	CreateStaticLibraryFileName(name) {
		return Path.new("%(name).lib")
	}

	/// <summary>
	/// Gets the dynamic library file extension for the compiler
	/// TODO: This is platform specific
	/// </summary>
	DynamicLibraryFileExtension { "dll" }
	DynamicLibraryLinkFileExtension { "lib" }

	/// <summary>
	/// Gets the resource file extension for the compiler
	/// </summary>
	ResourceFileExtension { "res" }

	/// <summary>
	/// Scan Dependencies
	/// </summary>
	CreateScanDependenciesOperations(arguments) {
		var operations = []

		for (translationUnitArguments in arguments.TranslationUnits) {
			// Build up the input/output sets
			var inputFiles = []
			inputFiles.add(translationUnitArguments.SourceFile)

			var outputFiles = []

			// Build the unique arguments for this translation unit
			var commandArguments = MSVCArgumentBuilder.BuildScanDependenciesArguments(
				arguments,
				translationUnitArguments)

			// Generate the operation
			var preprocessorOperation = ApprovedOperation.new(
				translationUnitArguments.SourceFile.toString,
				arguments.SourceRootDirectory,
				_scannerExecutable,
				commandArguments,
				inputFiles,
				outputFiles,
				MSVCCompiler.GetApprovedProcesses("cl.exe"))
			operations.add(preprocessorOperation)
		}

		return operations
	}

	/// <summary>
	/// Compile
	/// </summary>
	CreateCompileOperations(arguments) {
		var operations = []

		// Write the shared arguments to the response file
		var responseFile = arguments.ObjectDirectory + Path.new("SharedCompileArguments.rsp")
		var sharedCommandArguments = MSVCArgumentBuilder.BuildSharedCompilerArguments(arguments)
		var writeSharedArgumentsOperation = SharedOperations.CreateWriteFileOperation(
			arguments.TargetRootDirectory,
			responseFile,
			MSVCCompiler.CombineArguments(sharedCommandArguments))
		operations.add(writeSharedArgumentsOperation)

		// Initialize a shared input set
		var sharedInputFiles = []
		for (module in arguments.IncludeModules) {
			sharedInputFiles.add(module.value)
		}

		var absoluteResponseFile = arguments.TargetRootDirectory + responseFile

		// Generate the resource build operation if present
		if (arguments.ResourceFile) {
			var resourceFileArguments = arguments.ResourceFile

			// Build up the input/output sets
			var inputFiles = [] + sharedInputFiles
			inputFiles.add(resourceFileArguments.SourceFile)
			// TODO: The temp files require read access, need a way to tell build operation
			inputFiles.add(arguments.TargetRootDirectory + Path.new("fake_file"))
			var outputFiles = [
				arguments.TargetRootDirectory + resourceFileArguments.TargetFile,
			]

			// Build the unique arguments for this resource file
			var commandArguments = MSVCArgumentBuilder.BuildResourceCompilerArguments(
				arguments.TargetRootDirectory,
				arguments)

			// Generate the operation
			var buildOperation = BuildOperation.new(
				resourceFileArguments.SourceFile.toString,
				arguments.SourceRootDirectory,
				_rcExecutable,
				commandArguments,
				inputFiles,
				outputFiles)
			operations.add(buildOperation)
		}

		var internalModules = {}
		for (moduleUnitArguments in arguments.ModuleInterfaceUnits) {
			// Build up the input/output sets
			var inputFiles = [] + sharedInputFiles
			inputFiles.add(moduleUnitArguments.SourceFile)
			inputFiles.add(absoluteResponseFile)

			for (module in moduleUnitArguments.IncludeModules) {
				inputFiles.add(module.value)
			}

			var outputFiles = [
				arguments.TargetRootDirectory + moduleUnitArguments.TargetFile,
				arguments.TargetRootDirectory + moduleUnitArguments.ModuleInterfaceTarget,
			]

			// Build the unique arguments for this translation unit
			var commandArguments = MSVCArgumentBuilder.BuildInterfaceUnitCompilerArguments(
				arguments.TargetRootDirectory,
				moduleUnitArguments,
				absoluteResponseFile)

			// Generate the operation
			var buildOperation = ApprovedOperation.new(
				moduleUnitArguments.SourceFile.toString,
				arguments.SourceRootDirectory,
				_compilerExecutable,
				commandArguments,
				inputFiles,
				outputFiles,
				MSVCCompiler.GetApprovedProcesses("cl.exe"))
			operations.add(buildOperation)

			// Add our module interface back in for the downstream compilers
			internalModules[moduleUnitArguments.ModuleName] = arguments.TargetRootDirectory + moduleUnitArguments.ModuleInterfaceTarget
		}

		for (translationUnitArguments in arguments.TranslationUnits) {
			// Build up the input/output sets
			var inputFiles = [] + sharedInputFiles
			inputFiles.add(translationUnitArguments.SourceFile)
			inputFiles.add(absoluteResponseFile)

			for (module in translationUnitArguments.IncludeModules) {
				inputFiles.add(module.value)
			}

			for (module in internalModules) {
				inputFiles.add(module.value)
			}

			var outputFiles = [
				arguments.TargetRootDirectory + translationUnitArguments.TargetFile,
			]

			// Build the unique arguments for this translation unit
			var commandArguments = MSVCArgumentBuilder.BuildTranslationUnitCompilerArguments(
				arguments.TargetRootDirectory,
				translationUnitArguments,
				absoluteResponseFile,
				internalModules)

			// Generate the operation
			var buildOperation = ApprovedOperation.new(
				translationUnitArguments.SourceFile.toString,
				arguments.SourceRootDirectory,
				_compilerExecutable,
				commandArguments,
				inputFiles,
				outputFiles,
				MSVCCompiler.GetApprovedProcesses("cl.exe"))
			operations.add(buildOperation)
		}

		for (assemblyUnitArguments in arguments.AssemblyUnits) {
			// Build up the input/output sets
			var inputFiles = [] + sharedInputFiles
			inputFiles.add(assemblyUnitArguments.SourceFile)

			var outputFiles = [
				arguments.TargetRootDirectory + assemblyUnitArguments.TargetFile,
			]

			// Build the unique arguments for this assembly unit
			var commandArguments = MSVCArgumentBuilder.BuildAssemblyUnitCompilerArguments(
				arguments.TargetRootDirectory,
				arguments,
				assemblyUnitArguments)

			// Generate the operation
			var buildOperation = BuildOperation.new(
				assemblyUnitArguments.SourceFile.toString,
				arguments.SourceRootDirectory,
				_mlExecutable,
				commandArguments,
				inputFiles,
				outputFiles)
			operations.add(buildOperation)
		}

		return operations
	}

	/// <summary>
	/// Link
	/// </summary>
	CreateLinkOperation(arguments) {
		// Select the correct executable for linking libraries or executables
		var executablePath
		var approvedProcesses = []
		if (arguments.TargetType == LinkTarget.StaticLibrary) {
			executablePath = _libraryExecutable
		} else if (arguments.TargetType == LinkTarget.DynamicLibrary ||
			arguments.TargetType == LinkTarget.Executable ||
			arguments.TargetType == LinkTarget.WindowsApplication) {
			executablePath = _linkerExecutable
			approvedProcesses = MSVCCompiler.GetApprovedProcesses("link.exe")
		} else {
			Fiber.abort("Unknown LinkTarget.")
		}

		// Build the set of input/output files along with the arguments
		var inputFiles = []
		inputFiles = inputFiles + arguments.LibraryFiles
		inputFiles = inputFiles + arguments.ObjectFiles
		var outputFiles = [
			arguments.TargetRootDirectory + arguments.TargetFile,
		]
		var commandArguments = MSVCArgumentBuilder.BuildLinkerArguments(arguments)

		var buildOperation = ApprovedOperation.new(
			arguments.TargetFile.toString,
			arguments.TargetRootDirectory,
			executablePath,
			commandArguments,
			inputFiles,
			outputFiles,
			approvedProcesses)

		return buildOperation
	}

	/// <summary>
	/// The processes that the compiler and the linker leave running.
	/// The other tools (lib, rc, ml) were not seen to leave any, so nothing is approved for them.
	/// </summary>
	static GetApprovedProcesses(tool) {
		return [
			{
				"Name": "vctip.exe",
				"Reason": "MSVC %(tool) starts it and exits without waiting for it. Turning off the Visual Studio telemetry setting does not prevent it.",
			},
		]
	}

	static CombineArguments(arguments) {
		return arguments.join(" ")
	}
}
