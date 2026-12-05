# 用户资产

演示启动动画在 `../media/startup.mp4`，媒体说明在 `../media/MEDIA_NOTICE.md`。公开仓库不附带独立官方图标。

可通过 `scripts/Import-Animation.ps1` 换成自己的 MP4。自定义图标可在构建时通过 `-IconPath` 传入。除随附的这一个演示视频外，其他视频与个人图标被 `.gitignore` 排除。

<font color="green">macOS WebView 可使用本机的六段旁白。将可使用的音频按播放顺序命名为 `line-1.mp3` 至 `line-6.mp3`，放进仓库下的 `.local/startup-voice/`。构建时会把这些文件复制到本机 App 包，源文件由 Git 忽略。缺少音频时相应阶段会继续播放画面。</font>
