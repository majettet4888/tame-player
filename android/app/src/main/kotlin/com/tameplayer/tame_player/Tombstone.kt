package com.tameplayer.tame_player

/** Reads just enough of Android's crash record to say where it stopped: the signal and the parts that were running. */
class Tombstone(private val b: ByteArray) {
    private class Field(val no: Int, val num: Long, val from: Int, val to: Int)

    private fun fields(from: Int, to: Int): List<Field> {
        val out = ArrayList<Field>()
        var i = from
        fun varint(): Long {
            var r = 0L
            var s = 0
            while (i < to) {
                val x = b[i++].toInt()
                r = r or ((x and 0x7f).toLong() shl s)
                if (x and 0x80 == 0) break
                s += 7
            }
            return r
        }
        while (i < to) {
            val key = varint()
            val no = (key ushr 3).toInt()
            when ((key and 7).toInt()) {
                0 -> out.add(Field(no, varint(), 0, 0))
                1 -> i += 8
                2 -> {
                    val n = varint().toInt()
                    if (n < 0 || i + n > to) return out
                    out.add(Field(no, 0, i, i + n))
                    i += n
                }
                5 -> i += 4
                else -> return out
            }
        }
        return out
    }

    private fun text(f: Field?) = if (f == null) "" else String(b, f.from, f.to - f.from)

    fun short(): String {
        val all = fields(0, b.size)
        val tid = all.firstOrNull { it.no == 6 }?.num ?: 0
        val sig = all.firstOrNull { it.no == 10 }?.let { fields(it.from, it.to) } ?: emptyList()
        val head = listOf(2, 4).map { n -> text(sig.firstOrNull { it.no == n }) }.filter { it.isNotEmpty() }.joinToString(" ")
        val out = StringBuilder(head)
        for (t in all) {
            if (t.no != 16) continue
            val pair = fields(t.from, t.to)
            if ((pair.firstOrNull { it.no == 1 }?.num ?: 0) != tid) continue
            val th = pair.firstOrNull { it.no == 2 } ?: continue
            val f = fields(th.from, th.to)
            out.append("  in ").append(text(f.firstOrNull { it.no == 2 }))
            for (fr in f.filter { it.no == 4 }.take(9)) {
                val x = fields(fr.from, fr.to)
                val name = text(x.firstOrNull { it.no == 4 }).take(60)
                val part = text(x.firstOrNull { it.no == 6 }).substringAfterLast('/').substringAfterLast('!')
                val at = java.lang.Long.toHexString(x.firstOrNull { it.no == 1 }?.num ?: 0)
                out.append("\n").append(part).append("  ").append(at).append("  ").append(name)
            }
        }
        return out.toString()
    }
}
