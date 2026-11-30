package org.drslump.pandive

/**
 * Android allows only one GATT operation in flight per connection: a write
 * issued while another is pending makes writeCharacteristic() return false
 * and the packet is lost. Every write after setup goes through this gate:
 * [begin] waits until the previous operation finished (its
 * onCharacteristicWrite called [end]), or forces its way in after
 * [timeoutMs] so a lost callback can't stall the download for good.
 */
class GattOpGate(private val timeoutMs: Long = 2000) {
    private val lock = Object()
    private var busy = false

    /** Waits for the gate; returns false if it had to force it (timeout). */
    fun begin(): Boolean = synchronized(lock) {
        val deadline = System.currentTimeMillis() + timeoutMs
        while (busy) {
            val left = deadline - System.currentTimeMillis()
            if (left <= 0) break
            lock.wait(left)
        }
        val clean = !busy
        busy = true
        clean
    }

    /** The operation finished (or was never issued). */
    fun end() = synchronized(lock) {
        busy = false
        lock.notifyAll()
    }
}
