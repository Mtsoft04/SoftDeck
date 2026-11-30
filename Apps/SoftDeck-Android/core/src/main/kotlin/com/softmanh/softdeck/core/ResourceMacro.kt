package com.softmanh.softdeck.core

import kotlinx.serialization.Serializable

@Serializable
data class ResourceMacro(val steps: List<ResourceBinding>) {
    companion object {
        const val MAX_STEPS = 12
    }

    fun validate() {
        require(steps.size in 2..MAX_STEPS)
        val owner = steps.first().agentID
        steps.forEach {
            it.validate()
            require(it.agentID.equals(owner, ignoreCase = true))
        }
    }

    suspend fun run(
        agent: String,
        shouldStop: () -> Boolean,
        betweenSteps: suspend () -> Unit,
        execute: suspend (ResourceBinding) -> String?,
    ): ResourceMacroResult {
        validate()
        if (!steps.first().agentID.equals(agent, ignoreCase = true)) return ResourceMacroResult.WrongAgent
        for ((index, step) in steps.withIndex()) {
            if (index > 0) betweenSteps()
            if (shouldStop()) return ResourceMacroResult.Stopped
            val failure = execute(step)
            if (failure != null) return ResourceMacroResult.Failed(failure)
        }
        return if (shouldStop()) ResourceMacroResult.Stopped else ResourceMacroResult.Completed
    }
}

sealed interface ResourceMacroResult {
    data object Completed : ResourceMacroResult
    data object WrongAgent : ResourceMacroResult
    data object Stopped : ResourceMacroResult
    data class Failed(val code: String) : ResourceMacroResult
}
