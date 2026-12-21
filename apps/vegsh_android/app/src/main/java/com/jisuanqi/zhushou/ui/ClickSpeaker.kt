package com.jisuanqi.zhushou.ui

import android.content.Context
import android.content.SharedPreferences
import com.jisuanqi.zhushou.data.PrefsStore
import android.os.SystemClock
import android.speech.tts.TextToSpeech
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.widget.CompoundButton
import android.widget.TextView
import java.util.Locale

/**
 * 全局点击语音播报器（挂在 Activity.dispatchTouchEvent 上）。
 *
 * - ACTION_DOWN：记录触点命中的最具体 View；
 * - ACTION_MOVE 超出 touchSlop（或出现第二根手指）：取消，滑列表不乱播；
 * - ACTION_UP：未取消且仍落在同一个 View 内 → 用系统 TextToSpeech 念出该 View 的文案。
 * 不消费触摸事件，不依赖无障碍服务，不申请权限；TTS 引擎不可用时静默跳过。
 */
class ClickSpeaker(private val context: Context) {

    private val touchSlop = ViewConfiguration.get(context).scaledTouchSlop
    private val maxTextLength = 120
    private val minSpeakIntervalMs = 250L

    private var tts: TextToSpeech? = null
    private var pendingText: String? = null

    @Volatile
    private var ready = false

    @Volatile
    private var failed = false

    private var lastSpeakAt = 0L
    private var lastSpoken: String? = null

    private val prefs: SharedPreferences? = try {
        context.applicationContext.getSharedPreferences(PrefsStore.PREFS_NAME, Context.MODE_PRIVATE)
    } catch (_: Throwable) {
        null
    }

    /** 点击语音播报开关：每次播报前实时读取偏好，设置页切换立即生效。 */
    val enabled: Boolean
        get() = try {
            prefs?.getBoolean(KEY_CLICK_SPEECH_ENABLED, true) ?: true
        } catch (_: Throwable) {
            true
        }

    private var downView: View? = null
    private var downX = 0f
    private var downY = 0f
    private var downMultiTouch = false
    private var canceledByMove = false

    init {
        try {
            tts = TextToSpeech(context.applicationContext) { status ->
                if (status == TextToSpeech.SUCCESS) {
                    applyLanguage()
                    ready = true
                    val pending = pendingText
                    pendingText = null
                    if (pending != null) flush(pending)
                } else {
                    failed = true
                }
            }
        } catch (_: Throwable) {
            failed = true
        }
    }

    private fun applyLanguage() {
        val engine = tts ?: return
        try {
            val candidates = listOf(Locale.SIMPLIFIED_CHINESE, Locale.CHINESE, Locale.US)
            for (locale in candidates) {
                val available = engine.isLanguageAvailable(locale)
                if (available >= TextToSpeech.LANG_AVAILABLE) {
                    engine.setLanguage(locale)
                    break
                }
            }
        } catch (_: Throwable) {
            // 精简 ROM 的 TTS 引擎查询语言时可能抛异常，保留引擎默认语言继续用
        }
    }

    /** 在 Activity.dispatchTouchEvent 里调用；只观察，不消费事件。 */
    fun onTouchEvent(ev: MotionEvent, root: View?) {
        when (ev.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                downX = ev.rawX
                downY = ev.rawY
                downMultiTouch = false
                canceledByMove = false
                downView = if (root != null) findTouchTarget(root, root, downX, downY) else null
            }
            MotionEvent.ACTION_POINTER_DOWN -> {
                downMultiTouch = true
            }
            MotionEvent.ACTION_MOVE -> {
                if (downMultiTouch) {
                    canceledByMove = true
                    return
                }
                if (canceledByMove) return
                val dx = ev.rawX - downX
                val dy = ev.rawY - downY
                if (dx * dx + dy * dy > touchSlop * touchSlop) canceledByMove = true
            }
            MotionEvent.ACTION_UP -> {
                val target = downView
                downView = null
                if (target == null || canceledByMove || downMultiTouch) return
                if (!isPointInside(target, ev.rawX, ev.rawY)) return
                val text = extractText(target, null)
                if (!text.isNullOrBlank()) speak(text)
            }
            MotionEvent.ACTION_CANCEL -> {
                downView = null
                canceledByMove = true
            }
        }
    }

    /** 供代码里主动播报一段文字（例如没有对应 View 的语音反馈）。 */
    fun speak(text: String) {
        if (failed || !enabled) {
            pendingText = null
            return
        }
        val clean = clamp(text)
        if (clean.isEmpty()) return
        val now = SystemClock.uptimeMillis()
        // 同一句极小间隔内重复（例如程序化选中导致的连续回调）只读一次
        if (clean == lastSpoken && now - lastSpeakAt < minSpeakIntervalMs) return
        lastSpeakAt = now
        lastSpoken = clean
        if (!ready) {
            // TTS 尚未就绪：记住最后一句，就绪后立刻补播
            pendingText = clean
            return
        }
        flush(clean)
    }

    private fun flush(text: String) {
        try {
            tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "click")
        } catch (_: Throwable) {
        }
    }

    /** 关闭时立刻停止正在播报的内容。 */
    fun stopCurrent() {
        try {
            tts?.stop()
        } catch (_: Throwable) {
        }
        pendingText = null
    }

    fun release() {
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (_: Throwable) {
        }
        tts = null
        ready = false
        pendingText = null
        downView = null
    }

    // ------------------------------------------------------------ 命中测试

    /**
     * 从 root 递归找触点下「最深、最具体」的 View。
     * 子 View 整棵子树都读不出文字（如纯图标）时，回退到最近的带文字祖先。
     */
    private fun findTouchTarget(root: View, scope: View, rawX: Float, rawY: Float): View? {
        if (!isVisibleChain(root, scope)) return null
        if (root is ViewGroup) {
            // 倒序遍历：后添加的子 View 在 z 序上面，优先命中
            for (i in root.childCount - 1 downTo 0) {
                val child = root.getChildAt(i)
                if (child.visibility != View.VISIBLE) continue
                if (!isPointInside(child, rawX, rawY)) continue
                val deeper = findTouchTarget(child, scope, rawX, rawY)
                if (deeper != null) {
                    // 子树的文字提取内部已做祖先回退，这里只在命中节点完全不可读时才向上找
                    nearestTextAncestor(child, scope)?.let { return it }
                    return deeper
                }
            }
            return if (isSelectableOrTextual(root) && extractText(root, scope) != null) root else null
        }
        return if (extractText(root, scope) != null) root else null
    }

    /** 向上找带文字/描述的祖先，最多走到 scope（含）。 */
    private fun nearestTextAncestor(start: View, scope: View): View? {
        var current: View = start
        while (true) {
            if (extractText(current, scope) != null) return current
            if (current === scope) return null
            current = (current.parent as? View) ?: return null
        }
    }

    private fun isVisibleChain(view: View, stopAt: View): Boolean {
        var v: View? = view
        while (true) {
            val node = v ?: return true
            if (node.visibility != View.VISIBLE) return false
            if (node.alpha <= 0.01f) return false
            if (node === stopAt) return true
            v = node.parent as? View
        }
    }

    private fun isPointInside(view: View, rawX: Float, rawY: Float): Boolean {
        if (view.width <= 0 || view.height <= 0) return false
        val loc = IntArray(2)
        view.getLocationOnScreen(loc)
        return rawX >= loc[0] && rawX < loc[0] + view.width &&
            rawY >= loc[1] && rawY < loc[1] + view.height
    }

    /** 本身像可点控件：可点/长按/可勾选，或自带文字/描述。 */
    private fun isSelectableOrTextual(view: View): Boolean {
        if (view is CompoundButton) return true
        if (view.isClickable || view.isLongClickable) return true
        if (!view.contentDescription.isNullOrBlank()) return true
        if (view is TextView && !view.text.isNullOrBlank()) return true
        return false
    }

    // ------------------------------------------------------------ 文本提取

    /**
     * 依次尝试：自身 TextView 文本 → 自身 contentDescription → 子树第一个有文字的 TextView
     * → 子树第一个 contentDescription → 向上的带文字祖先（不越过 scope）。
     */
    private fun extractText(view: View, scope: View?): String? {
        textOf(view)?.let { return it }
        descOf(view)?.let { return it }
        findInSubtree(view) { textOf(it) }?.let { return it }
        findInSubtree(view) { descOf(it) }?.let { return it }
        // 点到无文字的装饰/图标：向上找最近的文字/描述祖先（不越过 scope）
        var parent: View? = view.parent as? View
        while (parent != null) {
            textOf(parent)?.let { return it }
            if (isSelectableOrTextual(parent)) descOf(parent)?.let { return it }
            if (parent === scope) break
            parent = parent.parent as? View
        }
        return null
    }

    private fun textOf(view: View): String? {
        if (view is TextView) {
            val t = view.text?.toString() ?: return null
            val c = clamp(t)
            if (c.isNotEmpty()) return c
        }
        return null
    }

    private fun descOf(view: View): String? {
        val d = view.contentDescription?.toString() ?: return null
        return clamp(d).takeIf { it.isNotEmpty() }
    }

    private fun findInSubtree(root: View, pick: (View) -> String?): String? {
        if (root !is ViewGroup) return null
        for (i in 0 until root.childCount) {
            val child = root.getChildAt(i)
            if (child.visibility != View.VISIBLE) continue
            pick(child)?.let { return it }
            findInSubtree(child, pick)?.let { return it }
        }
        return null
    }

    private fun clamp(text: String): String {
        val clean = WHITESPACE.replace(text, " ").trim()
        return if (clean.length > maxTextLength) clean.substring(0, maxTextLength) else clean
    }

    companion object {
        private val WHITESPACE = Regex("\\s+")
        private const val KEY_CLICK_SPEECH_ENABLED = "click_speech_enabled"
    }
}
