package bo.jose.bitacora.capture

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CaptureDiagnosticsTest {
    private val t0 = 1_000_000_000_000L

    @After
    fun reset() = CaptureDiagnostics.stop()

    private fun rec(now: Long, pkg: String = "bo.banco") =
        CaptureDiagnostics.record(now, pkg, "t", null, "x", "y", "msg")

    @Test
    fun apagadoPorDefectoYNoGuardaNada() {
        CaptureDiagnostics.stop()
        assertFalse(CaptureDiagnostics.isOn(t0))
        rec(t0)
        assertTrue(CaptureDiagnostics.snapshot(t0).isEmpty())
    }

    @Test
    fun guardaMientrasEstaEncendido() {
        CaptureDiagnostics.start(t0)
        assertTrue(CaptureDiagnostics.isOn(t0 + 1000))
        rec(t0 + 1000)
        val s = CaptureDiagnostics.snapshot(t0 + 2000)
        assertEquals(1, s.size)
        assertEquals("bo.banco", s[0]["package"])
        assertEquals("y", s[0]["bigText"])
        assertEquals("msg", s[0]["category"])
    }

    @Test
    fun seApagaSoloALos30MinutosYBorraTodo() {
        CaptureDiagnostics.start(t0)
        rec(t0 + 1000)
        val justBefore = t0 + CaptureDiagnostics.DURATION_MS - 1
        assertTrue(CaptureDiagnostics.isOn(justBefore))
        assertEquals(1, CaptureDiagnostics.snapshot(justBefore).size)

        val after = t0 + CaptureDiagnostics.DURATION_MS
        assertFalse(CaptureDiagnostics.isOn(after))
        assertTrue(CaptureDiagnostics.snapshot(after).isEmpty())
        // Aunque alguien consulte después, ya no queda nada guardado.
        assertTrue(CaptureDiagnostics.snapshot(t0 + 1000).isEmpty())
        assertEquals(0, CaptureDiagnostics.secondsLeft(after))
    }

    @Test
    fun duraExactamente30Minutos() {
        assertEquals(30L * 60 * 1000, CaptureDiagnostics.DURATION_MS)
        CaptureDiagnostics.start(t0)
        assertEquals(1800, CaptureDiagnostics.secondsLeft(t0))
        assertEquals(900, CaptureDiagnostics.secondsLeft(t0 + 900_000))
    }

    @Test
    fun detenerBorraLoGuardado() {
        CaptureDiagnostics.start(t0)
        rec(t0 + 10)
        CaptureDiagnostics.stop()
        assertFalse(CaptureDiagnostics.isOn(t0 + 20))
        assertTrue(CaptureDiagnostics.snapshot(t0 + 20).isEmpty())
        // Un registro tardío con el modo apagado no se guarda.
        rec(t0 + 30)
        assertTrue(CaptureDiagnostics.snapshot(t0 + 30).isEmpty())
    }

    @Test
    fun volverAEncenderEmpiezaDeCero() {
        CaptureDiagnostics.start(t0)
        rec(t0 + 10)
        CaptureDiagnostics.start(t0 + 100)
        assertTrue(CaptureDiagnostics.snapshot(t0 + 200).isEmpty())
    }

    @Test
    fun noPasaDe60Registros() {
        CaptureDiagnostics.start(t0)
        for (i in 1..80) rec(t0 + i, "bo.app$i")
        val s = CaptureDiagnostics.snapshot(t0 + 100)
        assertEquals(60, s.size)
        assertEquals("bo.app21", s.first()["package"])
        assertEquals("bo.app80", s.last()["package"])
    }
}
