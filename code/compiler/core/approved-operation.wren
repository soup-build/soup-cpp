// <copyright file="approved-operation.wren" company="Soup">
// Copyright (c) Soup. All rights reserved.
// </copyright>

import "soup|build-utils:./build-operation" for BuildOperation

/// <summary>
/// A build operation with the processes that its tool is known to leave running.
/// Each one is a table with the Name of the executable and the Reason it is approved.
/// </summary>
class ApprovedOperation is BuildOperation {
	construct new(
		title,
		workingDirectory,
		executable,
		arguments,
		declaredInput,
		declaredOutput,
		approvedProcesses) {
		super(title, workingDirectory, executable, arguments, declaredInput, declaredOutput)
		_approvedProcesses = approvedProcesses
	}

	ApprovedProcesses { _approvedProcesses }

	/// <summary>
	/// Get the approved processes of any build operation, a plain operation has none
	/// </summary>
	static GetApprovedProcesses(operation) {
		return operation is ApprovedOperation ? operation.ApprovedProcesses : []
	}

	==(other) {
		return this.toString == other.toString
	}

	/// <summary>
	/// The same text as a plain build operation when nothing is approved
	/// </summary>
	toString {
		if (_approvedProcesses.count == 0) {
			return super.toString
		}

		return "ApprovedOperation { %(super.toString), ApprovedProcesses=%(_approvedProcesses) }"
	}
}
