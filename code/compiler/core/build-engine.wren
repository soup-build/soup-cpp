// <copyright file="build-engine.wren" company="Soup">
// Copyright (c) Soup. All rights reserved.
// </copyright>

import "soup" for Soup
import "./approved-operation" for ApprovedOperation
import "./build-result" for BuildResult
import "./build-arguments" for BuildOptimizationLevel, BuildTargetType
import "./link-arguments" for LinkArguments, LinkTarget
import "./compile-arguments" for ModuleInterfaceUnitCompileArguments, OptimizationLevel, ResourceCompileArguments, SharedCompileArguments, TranslationUnitCompileArguments
import "soup|build-utils:./map-extensions" for MapExtensions
import "soup|build-utils:./path" for Path
import "soup|build-utils:./set" for Set
import "soup|build-utils:./shared-operations" for SharedOperations

/// <summary>
/// The build engine
/// </summary>
class BuildEngine {
	construct new(compiler) {
		_compiler = compiler
	}

	/// <summary>
	/// Generate the required preprocessor operations during pass 1 to scan the 
	/// input translation units and build up the module dependencies
	/// </summary>
	ExecutePass1(arguments) {
		var result = []

		// Ensure there are actually files to build
		if (arguments.SourceFiles.count != 0) {
			// Setup the shared properties
			var compileArguments = SharedCompileArguments.new()
			compileArguments.Standard = arguments.LanguageStandard
			compileArguments.SourceRootDirectory = arguments.SourceRootDirectory
			compileArguments.TargetRootDirectory = arguments.TargetRootDirectory
			compileArguments.ObjectDirectory = arguments.ObjectDirectory
			compileArguments.IncludeDirectories = arguments.IncludeDirectories + arguments.PublicIncludes
			compileArguments.PreprocessorDefinitions = arguments.PreprocessorDefinitions

			// Compile the individual module interface partition translation units
			var scanDependenciesUnits = []
			for (source in arguments.SourceFiles) {
				// Scan as a standard TU
				Soup.info("Generate Scan Dependencies Operation: %(source.File)")

				var scanDependenciesFileArguments = TranslationUnitCompileArguments.new()
				scanDependenciesFileArguments.SourceFile = source.File
				scanDependenciesFileArguments.TargetFile = arguments.ObjectDirectory + source.File
				scanDependenciesFileArguments.TargetFile.SetFileExtension(_compiler.ObjectFileExtension)

				scanDependenciesUnits.add(scanDependenciesFileArguments)
			}

			compileArguments.TranslationUnits = scanDependenciesUnits

			// Compile all source files as a single call
			var scanDependenciesOperations = _compiler.CreateScanDependenciesOperations(compileArguments) 

			// Discover the dependency tool
			var parseModuleExecutable = SharedOperations.ResolveRuntimeDependencyRunExecutable("mwasplund|parse-modules")

			// Convert all direct scans to use wrapper
			for (operation in scanDependenciesOperations) {
				var arguments = [
					"--",
					"%(operation.Executable)",
				] + operation.Arguments
				// The scanner runs inside of the wrapper, so what it leaves running is approved there
				var wrappedOperation = ApprovedOperation.new(
					"Scan " + operation.Title,
					operation.WorkingDirectory,
					parseModuleExecutable,
					arguments,
					operation.DeclaredInput,
					operation.DeclaredOutput,
					ApprovedOperation.GetApprovedProcesses(operation))
				result.add(wrappedOperation)
			}
		}

		return result
	}

	/// <summary>
	/// Generate the required build operations for the requested build on pass 2
	/// The full scan of input translation units will be complete and ready to use
	/// </summary>
	ExecutePass2(arguments) {
		var result = BuildResult.new()

		// All dependencies must include the entire interface dependency closure
		result.ModuleDependencies = {}
		MapExtensions.Append(result.ModuleDependencies, arguments.ModuleDependencies)

		// Ensure the output directories exists as the first step
		result.BuildOperations.add(
			SharedOperations.CreateCreateDirectoryOperation(
				arguments.TargetRootDirectory,
				arguments.ObjectDirectory))
		result.BuildOperations.add(
			SharedOperations.CreateCreateDirectoryOperation(
				arguments.TargetRootDirectory,
				arguments.BinaryDirectory))

		// Perform the core compilation of the source files
		this.CoreCompile(arguments, result)

		// Link the final target after all of the compile graph is done
		this.CoreLink(arguments, result)

		// Copy previous runtime dependencies after linking has completed
		this.CopyRuntimeDependencies(arguments, result)

		// Copy public headers
		this.CopyPublicHeaders(arguments, result)

		return result
	}

	/// <summary>
	/// Compile the module and source files
	/// </summary>
	CoreCompile(arguments, result) {
		// Ensure there are actually files to build
		if (arguments.SourceFiles.count != 0 ||
			arguments.AssemblySourceFiles.count != 0) {

			// Track output folders
			var objectFolderSet = Set.new()

			// Setup the shared properties
			var compileArguments = SharedCompileArguments.new()
			compileArguments.Standard = arguments.LanguageStandard
			compileArguments.Optimize = this.ConvertBuildOptimizationLevel(arguments.OptimizationLevel)
			compileArguments.SourceRootDirectory = arguments.SourceRootDirectory
			compileArguments.TargetRootDirectory = arguments.TargetRootDirectory
			compileArguments.ObjectDirectory = arguments.ObjectDirectory
			compileArguments.IncludeDirectories = arguments.IncludeDirectories + arguments.PublicIncludes
			compileArguments.IncludeModules = arguments.ModuleDependencies
			compileArguments.PreprocessorDefinitions = arguments.PreprocessorDefinitions
			compileArguments.GenerateSourceDebugInfo = arguments.GenerateSourceDebugInfo
			compileArguments.EnableWarningsAsErrors = arguments.EnableWarningsAsErrors
			compileArguments.DisabledWarnings = arguments.DisabledWarnings
			compileArguments.EnabledWarnings = arguments.EnabledWarnings
			compileArguments.CustomProperties = arguments.CustomProperties

			// Compile the resource file if present
			if (arguments.ResourceFile) {
				Soup.info("Generate Resource File Compile: %(arguments.ResourceFile)")

				objectFolderSet.add(arguments.ResourceFile.GetParent())

				var compiledResourceFile =
					arguments.ObjectDirectory +
					arguments.ResourceFile
				compiledResourceFile.SetFileExtension(_compiler.ResourceFileExtension)

				var compileResourceFileArguments = ResourceCompileArguments.new()
				compileResourceFileArguments.SourceFile = arguments.ResourceFile
				compileResourceFileArguments.TargetFile = compiledResourceFile

				// Add the resource file arguments to the shared build definition
				compileArguments.ResourceFile = compileResourceFileArguments
			}

			// Build up the entire Dependency Closure for each file
			var moduleDependencyLookup = {}
			var moduleInterfaceFileLookup = {}
			for (source in arguments.SourceFiles) {
				if (!(source.Module is Null) && source.IsInterface) {
					var moduleName = source.getFullModuleName()

					// TODO: Tell clang they are need to stop forcing a file naming convention when we already tell them the module name...
					// Place the partition interface files in the object directory as they are intermediate results
					var interfaceFile = source.Partition is Null ?
						arguments.BinaryDirectory + Path.new("%(source.Module).%(_compiler.ModuleFileExtension)") :
						arguments.ObjectDirectory + Path.new("%(source.Module)-%(source.Partition).%(_compiler.ModuleFileExtension)")

					moduleInterfaceFileLookup[moduleName] = interfaceFile
					moduleDependencyLookup[moduleName] = source.Imports
				}
			}

			// Compile the individual module interface partition translation units
			var compileModuleInterfaceUnits = []
			var compileTranslationUnits = []
			var allPartitionInterfaces = {}
			for (source in arguments.SourceFiles) {
				objectFolderSet.add(source.File.GetParent())

				if (!(source.Module is Null)) {
					if (source.IsInterface) {
						// Compile the module unit
						Soup.info("Generate Compile Module Interface Operation: %(source.File)")

						var moduleName = source.getFullModuleName()
						var objectFile = arguments.ObjectDirectory + source.File
						objectFile.SetFileExtension(_compiler.ObjectFileExtension)

						var moduleInterfaceFile = moduleInterfaceFileLookup[moduleName]

						var dependencyClosure = Set.new()
						this.BuildClosure(dependencyClosure, moduleName, moduleDependencyLookup)
						if (dependencyClosure.contains(moduleName)) {
							Fiber.abort("Circular partition references in: %(source.File)")
						}

						var imports = {}
						for (dependencyModule in dependencyClosure.list) {
							// Dependency modules will not be in the set
							if (moduleInterfaceFileLookup.containsKey(dependencyModule)) {
								imports[dependencyModule] = arguments.TargetRootDirectory + moduleInterfaceFileLookup[dependencyModule]
							}
						}

						var compileFileArguments = ModuleInterfaceUnitCompileArguments.new()
						compileFileArguments.ModuleName = moduleName
						compileFileArguments.SourceFile = source.Root + source.File
						compileFileArguments.TargetFile = objectFile
						compileFileArguments.IncludeModules = imports
						compileFileArguments.ModuleInterfaceTarget = moduleInterfaceFile

						compileModuleInterfaceUnits.add(compileFileArguments)
						allPartitionInterfaces[moduleName] = arguments.TargetRootDirectory + moduleInterfaceFile
					} else {
						// Compile as a standard TU
						Soup.info("Generate Compile Module Implementation Operation: %(source.File)")

						var moduleName = source.getFullModuleName()
						var objectFile = arguments.ObjectDirectory + source.File
						objectFile.SetFileExtension(_compiler.ObjectFileExtension)

						var dependencyClosure = Set.new()
						this.BuildClosure(dependencyClosure, moduleName, moduleDependencyLookup)
						if (dependencyClosure.contains(moduleName)) {
							Fiber.abort("Circular partition references in: %(source.File)")
						}

						var imports = {}
						for (dependencyModule in dependencyClosure.list) {
							// Dependency modules will not be in the set
							if (moduleInterfaceFileLookup.containsKey(dependencyModule)) {
								imports[dependencyModule] = arguments.TargetRootDirectory + moduleInterfaceFileLookup[dependencyModule]
							}
						}

						var compileFileArguments = TranslationUnitCompileArguments.new()
						compileFileArguments.SourceFile = source.Root + source.File
						compileFileArguments.TargetFile = objectFile
						compileFileArguments.IncludeModules = imports

						compileTranslationUnits.add(compileFileArguments)
					}
				} else {
					// Compile as a standard TU
					Soup.info("Generate Compile Operation: %(source.File)")

					var compileFileArguments = TranslationUnitCompileArguments.new()
					compileFileArguments.SourceFile = source.File
					compileFileArguments.TargetFile = arguments.ObjectDirectory + source.File
					compileFileArguments.TargetFile.SetFileExtension(_compiler.ObjectFileExtension)

					compileTranslationUnits.add(compileFileArguments)
				}
			}

			// Ensure the output directories exists
			for (folder in objectFolderSet.list) {
				if (!(folder.IsEmpty)) {
					var objectFolder = arguments.ObjectDirectory + folder
					Soup.info("Ensure Object Folder: %(objectFolder)")
					result.BuildOperations.add(
						SharedOperations.CreateCreateDirectoryOperation(
							arguments.TargetRootDirectory,
							objectFolder))
				}
			}

			// Add all partition unit interface files as module dependencies since MSVC does not
			// combine the interfaces into the final interface unit
			for (module in allPartitionInterfaces) {
				result.ModuleDependencies[module.key] = module.value
			}

			compileArguments.ModuleInterfaceUnits = compileModuleInterfaceUnits
			compileArguments.TranslationUnits = compileTranslationUnits

			// Compile the individual assembly units
			var compileAssemblyUnits = []
			for (file in arguments.AssemblySourceFiles) {
				Soup.info("Generate Compile Assembly Operation: %(file)")

				var compileFileArguments = TranslationUnitCompileArguments.new()
				compileFileArguments.SourceFile = file
				compileFileArguments.TargetFile = arguments.ObjectDirectory + file
				compileFileArguments.TargetFile.SetFileExtension(_compiler.ObjectFileExtension)

				compileAssemblyUnits.add(compileFileArguments)
			}

			compileArguments.AssemblyUnits = compileAssemblyUnits

			// Compile all source files as a single call
			var compileOperations = _compiler.CreateCompileOperations(compileArguments)
			for (operation in compileOperations) {
				result.BuildOperations.add(operation)
			}
		}
	}

	/// <summary>
	/// Link the library
	/// </summary>
	CoreLink(
		arguments,
		result) {
		Soup.info("CoreLink")

		var targetFile
		var implementationFile
		if (arguments.TargetType == BuildTargetType.StaticLibrary) {
			targetFile = arguments.BinaryDirectory +
				_compiler.CreateStaticLibraryFileName(arguments.TargetName)
		} else if (arguments.TargetType == BuildTargetType.DynamicLibrary) {
			targetFile = arguments.BinaryDirectory +
				Path.new(arguments.TargetName + "." + _compiler.DynamicLibraryFileExtension)
			implementationFile = arguments.BinaryDirectory +
				Path.new(arguments.TargetName + "." + _compiler.DynamicLibraryLinkFileExtension)
		} else if (arguments.TargetType == BuildTargetType.Executable ||
			arguments.TargetType == BuildTargetType.WindowsApplication) {
			targetFile = arguments.BinaryDirectory + Path.new(arguments.TargetName)
			if (arguments.TargetSystem == "Win32") {
				targetFile.SetFileExtension("exe")
			}
		} else {
			Fiber.abort("Unknown build target type.")
		}

		Soup.info("Linking target")

		var linkArguments = LinkArguments.new()
		linkArguments.TargetFile = targetFile
		linkArguments.TargetArchitecture = arguments.TargetArchitecture
		linkArguments.ImplementationFile = implementationFile
		linkArguments.TargetRootDirectory = arguments.TargetRootDirectory
		linkArguments.LibraryPaths = arguments.LibraryPaths
		linkArguments.GenerateSourceDebugInfo = arguments.GenerateSourceDebugInfo

		// Build up the set of object files
		var objectFiles = []

		// Add the resource file if present
		if (!(arguments.ResourceFile is Null)) {
			var compiledResourceFile =
				arguments.ObjectDirectory +
				arguments.ResourceFile
			compiledResourceFile.SetFileExtension(_compiler.ResourceFileExtension)

			objectFiles.add(compiledResourceFile)
		}

		// Add the implementation unit object files
		for (source in arguments.SourceFiles) {
			var objectFile = arguments.ObjectDirectory + source.File
			objectFile.SetFileExtension(_compiler.ObjectFileExtension)
			objectFiles.add(objectFile)
		}

		// Add the assembly unit object files
		for (source in arguments.AssemblySourceFiles) {
			var objectFile = arguments.ObjectDirectory + source
			objectFile.SetFileExtension(_compiler.ObjectFileExtension)
			objectFiles.add(objectFile)
		}

		linkArguments.ObjectFiles = objectFiles

		// Only resolve link libraries if not a library ourself
		if (arguments.TargetType != BuildTargetType.StaticLibrary) {
			linkArguments.ExternalLibraryFiles = arguments.PlatformLinkDependencies
			linkArguments.LibraryFiles = arguments.LinkDependencies
		}

		// Translate the target type into the link target
		// and determine what dependencies to inject into downstream builds
		if (arguments.TargetType == BuildTargetType.StaticLibrary) {
			linkArguments.TargetType = LinkTarget.StaticLibrary
			
			// Add the library as a link dependency and all recursive libraries
			// Ensure we link this library before the other dependencies
			result.LinkDependencies = [] + arguments.LinkDependencies
			if (objectFiles.count != 0) { 
				var absoluteTargetFile = linkArguments.TargetFile.HasRoot ?
					linkArguments.TargetFile :
					linkArguments.TargetRootDirectory + linkArguments.TargetFile
				result.LinkDependencies.insert(0, absoluteTargetFile)
			} else {
				Soup.info("Skipping link dependency target with no object files")
			}
		} else if (arguments.TargetType == BuildTargetType.DynamicLibrary) {
			linkArguments.TargetType = LinkTarget.DynamicLibrary

			// Add the DLL as a runtime dependency
			var absoluteTargetFile = linkArguments.TargetFile.HasRoot ?
				linkArguments.TargetFile :
				linkArguments.TargetRootDirectory + linkArguments.TargetFile
			result.RuntimeDependencies.add(absoluteTargetFile)

			// Clear out all previous link dependencies and replace with the 
			// single implementation library for the DLL
			// Ensure we link this library before the other dependencies
			var absoluteImplementationFile = linkArguments.ImplementationFile.HasRoot ?
				linkArguments.ImplementationFile :
				linkArguments.TargetRootDirectory + linkArguments.ImplementationFile
			result.LinkDependencies.insert(0, absoluteImplementationFile)

			// Set the targe file
			result.TargetFile = absoluteTargetFile
		} else if (arguments.TargetType == BuildTargetType.Executable) {
			linkArguments.TargetType = LinkTarget.Executable

			// Add the Executable as a runtime dependency
			var absoluteTargetFile = linkArguments.TargetFile.HasRoot ?
				linkArguments.TargetFile :
				linkArguments.TargetRootDirectory + linkArguments.TargetFile
			result.RuntimeDependencies.add(absoluteTargetFile)

			// All link dependencies stop here.

			// Set the targe file
			result.TargetFile = absoluteTargetFile
		} else if (arguments.TargetType == BuildTargetType.WindowsApplication) {
			linkArguments.TargetType = LinkTarget.WindowsApplication

			// Add the Executable as a runtime dependency
			var absoluteTargetFile = linkArguments.TargetFile.HasRoot ?
				linkArguments.TargetFile :
				linkArguments.TargetRootDirectory + linkArguments.TargetFile
			result.RuntimeDependencies.add(absoluteTargetFile)

			// All link dependencies stop here.

			// Set the targe file
			result.TargetFile = absoluteTargetFile
		} else {
			Fiber.abort("Unknown build target type.")
		}

		// Perform the link
		Soup.info("Generate Link Operation: %(linkArguments.TargetFile)")
		var linkOperation = _compiler.CreateLinkOperation(linkArguments)
		result.BuildOperations.add(linkOperation)

		// Pass along the link arguments for internal access
		result.InternalLinkDependencies = []
		result.InternalLinkDependencies = result.InternalLinkDependencies + arguments.LinkDependencies
		for (file in linkArguments.ObjectFiles) {
			result.InternalLinkDependencies.add(file)
		}
	}

	/// <summary>
	/// Copy runtime dependencies
	/// </summary>
	CopyRuntimeDependencies(arguments, result) {
		if (arguments.TargetType == BuildTargetType.Executable ||
			arguments.TargetType == BuildTargetType.WindowsApplication ||
			arguments.TargetType == BuildTargetType.DynamicLibrary) {
			for (source in arguments.RuntimeDependencies) {
				var target = arguments.BinaryDirectory + Path.new(source.GetFileName())
				var operation = SharedOperations.CreateCopyFileOperation(
					arguments.TargetRootDirectory,
					source,
					target)
				result.BuildOperations.add(operation)

				// Add the copied file as the new runtime dependency
				result.RuntimeDependencies.add(target)
			}
		} else {
			// Pass along all runtime dependencies in their original location
			for (source in arguments.RuntimeDependencies) {
				result.RuntimeDependencies.add(source)
			}
		}
	}

	/// <summary>
	/// Copy public headers
	/// </summary>
	CopyPublicHeaders(arguments, result) {
		// Convert header sets into public includes for downstream dependencies
		if (arguments.PublicHeaderSets.count > 0) {
			Soup.info("Setup Public Headers")
			var includeDirectory = Path.new("include/")

			// Pass along the output include folder
			result.PublicIncludes.add(arguments.TargetRootDirectory + includeDirectory)

			var folderSet = Set.new()
			folderSet.add(includeDirectory)

			for (fileSet in arguments.PublicHeaderSets) {
				Soup.info("Copy Header Set: %(fileSet.Root)")
				var includeSetDirectory = includeDirectory
				if (!(fileSet.Target is Null)) {
					includeSetDirectory = includeSetDirectory + fileSet.Target
				}

				for (file in fileSet.Files) {
					// Track all unique sub folders
					folderSet.add(includeSetDirectory + file.GetParent())
					
					// Copy the script files to the output
					Soup.info("Generate Copy Header: %(file)")
					var operation = SharedOperations.CreateCopyFileOperation(
							arguments.TargetRootDirectory,
							arguments.SourceRootDirectory + fileSet.Root + file,
							includeSetDirectory + file)
							
						result.BuildOperations.add(operation)
				}
			}

			// Ensure the output directories exists
			for (folder in folderSet.list) {
				result.BuildOperations.add(
					SharedOperations.CreateCreateDirectoryOperation(
						arguments.TargetRootDirectory,
						folder))
			}
		}

		// Pass along our public headers to ensure chaining includes works correctly
		if (arguments.PublicIncludes.count > 0) {
			Soup.info("Pass Along Public Includes")

			for (directory in arguments.PublicIncludes) {
				result.PublicIncludes.add(directory)
			}
		}
	}

	BuildClosure(closure, module, moduleDependencyLookup) {
		if (moduleDependencyLookup.containsKey(module)) {
			var moduleParts = module.split(":")
			for (childModule in moduleDependencyLookup[module]) {
				var fullChildModule = childModule
				if (childModule.startsWith(":")) {
					fullChildModule = moduleParts[0] + childModule
				}
				closure.add(fullChildModule)
				this.BuildClosure(closure, fullChildModule, moduleDependencyLookup)
			}
		} else {
			// TODO: Verify all imports are included as dependencies
			// For now assume non-internal modules are already included
			// Soup.warning("Import an unknown module %(module)")
		}
	}

	ConvertBuildOptimizationLevel(value) {
		if (value == BuildOptimizationLevel.None) {
			return OptimizationLevel.None
		} else if (value == BuildOptimizationLevel.Speed) {
			return OptimizationLevel.Speed
		} else if (value == BuildOptimizationLevel.Size) {
			return OptimizationLevel.Size
		} else {
			Fiber.abort("Unknown BuildOptimizationLevel.")
		}
	}
}