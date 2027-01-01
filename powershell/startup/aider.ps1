# Ignore, not SilentlyContinue: a miss must leave no record in $Error.
if (Get-Command aider -ErrorAction Ignore) {
    $envFilePath = "$env:DOTFILES\aider.env"

    if (Test-Path $envFilePath) {
        Get-Content $envFilePath | ForEach-Object {
            if ($_ -match "^(.*?)=(.*)$") {
                $envName = $matches[1]
                $envValue = $matches[2]
                Set-Item -Path "Env:$envName" -Value $envValue
            }
        }
    }

    $env:AIDER_EDITOR = "code --wait"

    $commitPromptPath = "$env:DOTFILES\aider.commit_prompt"
    if (Test-Path $commitPromptPath) {
        $env:AIDER_COMMIT_PROMPT = Get-Content $commitPromptPath -Raw
    }
}
