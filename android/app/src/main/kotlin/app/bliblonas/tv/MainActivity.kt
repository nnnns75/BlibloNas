package app.bliblonas.tv

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.viewModels

class MainActivity : ComponentActivity() {
    private val model: AppModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { App(model) }
    }

    // Reçoit les changements des autres appareils au retour, envoie les siens au départ.
    override fun onStart() {
        super.onStart()
        model.scheduleSync(0)
    }

    override fun onStop() {
        super.onStop()
        model.scheduleSync(0)
    }
}
