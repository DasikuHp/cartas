# MECÁNICAS — estado real a 29 jul 2026

Qué hace el juego HOY, mecánica por mecánica, con lo que está muerto o incumplido
marcado. Escrito antes de la reconversión de mazos para no perder nada por el camino.

---

## 1. El combate

**Turno.** Robas 5, tienes 3 de energía. Juegas cartas hasta que se acaba la
energía o lo decides. Al pasar turno: descartas la mano, tikean tus estados,
actúan los enemigos, tikean los suyos, y vuelves a empezar.

**La cola.** Nada se resuelve inline: todo se encola y se drena en orden
(`action_queue.gd`, reglas R1-R6). Un estado que reacciona a un golpe encola su
respuesta en la misma cascada. Esto es lo que permite que el AnimDirector grabe la
cascada y la reproduzca paso a paso con su hitstop y su shake.

**Ops de carta** (8, y dos son de un solo mazo): `damage`, `block`, `heal`,
`draw`, `energy`, `apply_power`, `exhaust_self`, `flip` (solo burgués),
`pay_debt` (solo burgués).

**Lo que la UI cuenta:** el brazo-vida por bandas, los tres brazos de energía, el
aviso de intención con la cifra grande y el total entrante, el atril para leer una
carta entera, el grimorio de fusiones forjadas y el altar de sacrificio.

---

## 2. Los estados

Once implementados. El molde es: **un estado base que muerde, y peldaños encima
que le cambian las REGLAS al de abajo, nunca el número**.

| Estado | Qué hace | Quién lo aplica |
|---|---|---|
| `pudredumbre` | al fin de tu turno pierdes stacks de HP (ignora bloqueo) y mengua 1 | 7 cartas del leproso, enemigos |
| `gangrena` | la Pudredumbre **deja de menguar** | **NADIE — muerto** |
| `lepra` | la Pudredumbre **crece** y contagia 1 a todo lo vivo, tú incluido | **solo un peldaño de fusión** |
| `deuda` | igual que Pudredumbre pero **CRECE** cada turno; se paga con `pay_debt` | 8 cartas del burgués, sobre SÍ MISMO |
| `mora` | la Deuda **deja de poder pagarse** | 1 carta |
| `embargo` | al cerrar el combate pierdes 1 carta del MAZO por stack | 1 carta |
| `quemadura` | muerde y mengua 1 | 4 cartas del mago |
| `enredo` | muerde y **no decae nunca** | 6 cartas del mago |
| `thorns` | contragolpe al recibir un ataque | los tres mazos |
| `regen` | cura al empezar tu turno, decae 1 | los tres mazos |
| `strength` | suma daño a los ataques | los tres mazos |

**Candados del bestiario** (los ponen los enemigos, nunca tus cartas):
`sello_ataque` (no juegas ataques), `sello_guardia` (no juegas habilidades),
`cerrojo` (máx 3 cartas por turno), `ordalia` (prueba de pulso al empezar el turno
o pierdes el turno entero). Todos decaen al acabar tu turno.

**Muerto o incumplido:** Gangrena no la aplica ninguna carta. Lepra solo aparece en
un peldaño de fusión. La escalera PUDREDUMBRE→GANGRENA→LEPRA, que es la identidad
declarada del leproso, **no se puede construir jugando**.

---

## 3. Los sellos

Se ganan en el botín, se pegan a una carta concreta, la modifican para siempre y
**sobreviven a cualquier fusión** (lo nacido hereda los de sus dos padres). Son la
capa de profundidad combinatoria: pocos modificadores × muchas cartas.

| Sello | Qué hace |
|---|---|
| Sanguijuela | al infligir daño, te curas la mitad |
| Enjambre | la carta se juega dos veces; cuesta 1 más |
| Ceniza | duplica sus importes, pero se consume al jugarla |
| Coro | después de jugarla, la siguiente cuesta 0 |
| Mortaja | gana daño igual al bloqueo que tengas puesto |
| Hambre | +1 permanente cada vez que la juegas |
| Grieta | aplica Pudredumbre igual al daño que inflige |

**Fricción conocida:** Grieta está cableado a `pudredumbre` — en el mazo del mago o
del burgués aplicaría el estado del leproso.

---

## 4. La fusión (lo que hay que reconvertir)

**Dos sitios donde se funde.** El ALTAR, dentro del combate: cuesta 1 de energía,
nace una carta EFÍMERA que se consume al jugarla — es tempo, no construcción. Y la
CÁMARA, entre combates: cuesta 1 de plasma y la carta se queda en el mazo.

**La dirección importa.** El primero que eliges es el PRINCIPAL: su identidad
manda. A+B y B+A dan cartas distintas.

**La escalera.** Cada carta tiene un peldaño. Fusionar dos del mismo peldaño sube
uno entero; fusionar peldaños distintos sube medio (subtier). Sin techo en la
aritmética.

**El tenedor: tres brazos, siempre.**
- **ASCENSO** — la vía limpia. Sube de peldaño, sin factura.
- **ABERRACIÓN** — cae al lado negativo. Más fuerte, y te cobra **maldiciones de
  MAZO** que pesan mientras la carta exista, la juegues o no (pierdes vida cada
  turno, menos energía, menos robo, o no puedes atacar).
- **VESTIGIO** — cae siempre al peldaño 1. Pobre pero limpio.

**Qué carta sale**, en este orden: receta de par concreto (solo ascenso) → carta
autorada del peldaño con familia → arquetipo por par de familias → suma
aritmética. Los tres primeros son contenido escrito a mano; el último es la red.

**LOS TOPES QUE HAY HOY, y son solo dos:**
1. **El plasma.** Es el único grifo: sin plasma no hay fusión permanente.
2. Una carta no se fusiona consigo misma, y una plantilla sin efectos no vale.

El viejo tope *"una híbrida no puede volver a fusionarse"* **se retiró**: sin él la
escalera no podía pasar del peldaño 2. Así que hoy **ya se puede fusionar todo con
todo, en cadena y sin techo**.

**EL PROBLEMA REAL: el contenido se acaba en el peldaño 3.** Las tablas autoradas
cubren entradas de peldaño 1 y 2 (`1+1`, `2+1`, `1+2`, `2+2`), o sea resultados
hasta 3. Fusiona dos cartas de peldaño 3 y no hay carta escrita: cae a la suma
aritmética y sale un engendro con nombre genérico. **Ese es el techo de verdad, y
hoy no está declarado en ninguna parte ni se le dice al jugador.**

Cobertura autorada: 72 peldaños (24 por mazo) + 36 arquetipos por par de familias
(solo leproso) + 12 vestigios + 8 recetas de par concreto (solo leproso).

---

## 5. La run y la espiral

Seis nodos: combates, una élite, un descanso y el jefe. Tras cada victoria, el
BOTÍN: una vía y solo una — dos sellos, o tres cartas ya mejoradas, o el plasma que
abre la cámara.

Ganar el acto **no acaba la run**: da otra VUELTA con el mismo mazo y una regla
nueva en contra. LA VIGILIA (empiezas cada combate con una ordalía), EL ENJAMBRE
(combates de dos en dos), LA MORDAZA (entras con un tipo de carta sellado), LA
USURA (robas una carta menos). Agotadas las cuatro, los bichos empiezan a crecer.
La primera vuelta perdona: los enemigos entran con 12% menos de vida.

---

## 6. El bestiario y su cerebro

**Uno solo para todos.** Cada bicho es una boca del mismo cerebro; lo único suyo
son las armas que tiene. La memoria se indexa por TÁCTICA, así que lo que aprende
la larva lo hereda el jefe.

**Ve tu mano entera** (cuánto puedes pegar, cuánto cubrirte, qué tienes sellado) y
decide con ella delante, después de que robes. Contras escritas a mano por
personaje. Lo que te mató se cuenta y pesa más. Aprende entre runs con media móvil
lenta, en fichero propio y por personaje.

**Armas:** robar cartas del mazo, sellar un tipo de carta, el cerrojo, el ritual
anti-arquetipo (te clava el estado que castiga a tu baraja) y la ordalía.

---

## 7. Lo que está roto o vacío, en una lista

1. **48% de las cartas son clones exactos** entre mazos (41 de 85). Leproso y mago
   son el mismo mazo con otro nombre de estado.
2. **Gangrena y Lepra no se pueden jugar.** La escalera del leproso no existe como
   mazo.
3. **El burgués no aplica ni un estado al enemigo.** Sus 10 `apply_power` van todos
   contra sí mismo.
4. **Solo el leproso tiene cartas mejorables** (`upgrade`). Los otros 58 no.
5. **El contenido de fusión se acaba en el peldaño 3** y no hay aviso.
6. **Solo el leproso tiene arte de fusión** (60 PNG). Mago y burgués enseñan el
   sigilo del ADN.
7. **32 de esos 60 artes están casi muertos**: son los arquetipos por par de
   familias, que la escalera solo usa como red.
8. `card_celula_madre` sigue sin implementar, con texto de especificación.
9. El sello Grieta aplica Pudredumbre en los tres mazos.
