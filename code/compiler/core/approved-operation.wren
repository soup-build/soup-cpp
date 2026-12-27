// <copyright file="approved-operation.wren" company="Soup">
// Copyright (c) Soup. All rights reserved.
// </copyright>

import "soup" for Soup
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
	/// Check if this version of Soup can be told about approved processes.
	/// An older one aborts on the calls that take them. It never fails an operation that leaves
	/// a process running, so there it is safe to leave the approvals out.
	/// </summary>
	static isSupported {
		var attributes = Soup.attributes
		if (attributes == null || attributes.self == null) return false
		var values = attributes.self[null]
		return values != null && values.containsKey("approvedProcesses")
	}

	/// <summary>
	/// Get the approved processes to pass on to Soup for any build operation.
	/// A plain operation has none, and neither has any operation when Soup does not support them.
	/// </summary>
	static GetApprovedProcesses(operation) {
		return operation is ApprovedOperation && isSupported ? operation.ApprovedProcesses : []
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
