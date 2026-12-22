// 운명의 주조장 Godot APK 빌드: assembleDebug 태스크가 Godot 내보내기를 실행한다.
tasks.register<Exec>("assembleDebug") {
    commandLine("bash", "-e", "build-godot.sh")
}
