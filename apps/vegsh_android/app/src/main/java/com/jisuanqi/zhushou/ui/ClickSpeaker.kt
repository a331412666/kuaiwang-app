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
import android.widget.Checkable
import android.widget.CompoundButton
import android.widget.TextView
import java.util.Locale

/**
 * 全局点击语音播报器（挂在 Activity.dispatchTouchEvent 上）。
 *
 * - ACTION_DOWN：记录触点命中的最具体 View，并沿父链确定真正被点的控件；
 * - ACTION_MOVE 超出 touchSlop（或出现第二根手指）：取消，滑列表不乱播；
 * - ACTION_UP：未取消且仍落在同一个控件内 → 用系统 TextToSpeech 念出该控件自身的文案。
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
    private var downText: String? = null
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
                val target = if (root != null) resolveTouchTarget(root, downX, downY) else null
                downView = target
                // 文字在按下时就按「被点的控件」取好，避免 UP 时界面已变化导致取到别的文字
                downText = target?.let { labelOf(it) }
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
                val text = downText
                downView = null
                downText = null
                if (target == null || canceledByMove || downMultiTouch) return
                if (!isPointInside(target, ev.rawX, ev.rawY)) return
                if (!text.isNullOrBlank()) speak(text)
            }
            MotionEvent.ACTION_CANCEL -> {
                downView = null
                downText = null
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
        downText = null
    }

    // ------------------------------------------------------------ 命中测试

    /**
     * 触点 → 被点的控件：
     * 1. 找触点下最深、可见且命中的叶子 View；
     * 2. 从叶子沿父链向上找第一个「可交互」的 View（按钮 / 开关 / 可点容器 / 列表项等），
     *    找不到就用叶子本身。
     */
    private fun resolveTouchTarget(scope: View, rawX: Float, rawY: Float): View? {
        val leaf = deepestHit(scope, rawX, rawY) ?: return null
        var current: View? = leaf
        while (current != null) {
            if (isInteractive(current)) return current
            if (current === scope) break
            current = current.parent as? View
        }
        return leaf
    }

    /** 从 scope 递归找触点下最深、可见、命中的 View；子 View 倒序 = z 序在上优先。 */
    private fun deepestHit(scope: View, rawX: Float, rawY: Float): View? {
        if (!isVisible(scope)) return null
        if (!isPointInside(scope, rawX, rawY)) return null
        if (scope !is ViewGroup) return scope
        for (i in scope.childCount - 1 downTo 0) {
            val child = scope.getChildAt(i)
            val hit = deepestHit(child, rawX, rawY)
            if (hit != null) return hit
        }
        return scope
    }

    /** 可交互控件：可点 / 可长按 / 可勾选 / 开关 / 选择项。 */
    private fun isInteractive(view: View): Boolean {
        if (!isVisible(view)) return false
        if (view is CompoundButton || view is Checkable) return true
        return view.isClickable || view.isLongClickable
    }

    private fun isVisible(view: View): Boolean {
        if (view.visibility != View.VISIBLE) return false
        if (view.alpha <= 0.01f) return false
        if (view.width <= 0 || view.height <= 0) return false
        return true
    }

    private fun isPointInside(view: View, rawX: Float, rawY: Float): Boolean {
        if (view.width <= 0 || view.height <= 0) return false
        val loc = IntArray(2)
        view.getLocationOnScreen(loc)
        return rawX >= loc[0] && rawX < loc[0] + view.width &&
            rawY >= loc[1] && rawY < loc[1] + view.height
    }

    // ------------------------------------------------------------ 文本提取

    /**
     * 取「被点控件自身」的文字，按优先级：
     * a. 控件自身 TextView 文字（含 Button / MaterialButton / Switch 等）；
     * b. 控件自身 contentDescription（如底栏 item）；
     * c. 控件子树里第一个非空 TextView 文字（如 btnConnectContainer → tvConnectLabel「点击连接」）；
     * d. 仅在 a/b/c 都为空时，才在最近的上层容器（最多 3 层）里找与控件同行的标题文字。
     */
    private fun labelOf(target: View): String? {
        textOf(target)?.let { return it }
        descOf(target)?.let { return it }
        findInSubtree(target) { textOf(it) }?.let { return it }
        // 4: 向上最多 3 层的容器里，找排在目标之前/附近的第一个文字（同行的标题）
        var parent = target.parent as? View
        var depth = 0
        while (parent != null && depth < 3 && parent !is android.widget.ScrollView && parent !is android.widget.AdapterView<*>) {
            // 跳过滚动容器/根容器：那会捡到整页的第一个文字
            val rowText = firstTextNear(parent, target)
            if (rowText != null) return rowText
            parent = parent.parent as? View
            depth++
        }
        return null
    }

    /** 在一层容器里找与 target 同级的第一个非空 TextView（优先排在 target 之前的）。 */
    private fun firstTextNear(container: View, target: View): String? {
        if (container !is ViewGroup) return null
        var after: String? = null
        for (i in 0 until container.childCount) {
            val child = container.getChildAt(i)
            if (child === target) continue
            if (child.visibility != View.VISIBLE) continue
            if (child is TextView) {
                textOf(child)?.let { return it }
            } else if (child is ViewGroup && child !== target && child !is android.widget.ScrollView) {
                // 兄弟容器（如标题 LinearLayout）里的文字；滚动容器（页面根）不参与，免得捡到整页标题
                findInSubtree(child) { textOf(it) }?.let {
                    if (after == null) after = it
                }
            }
        }
        return after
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
